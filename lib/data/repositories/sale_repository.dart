import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/fefo.dart';
import '../../domain/money.dart';
import '../../domain/payment_plan.dart';
import '../../domain/profit_math.dart';
import '../../domain/receipt.dart';
import '../db/app_database.dart';
import '../db/tables/sales_tables.dart' show paymentMethods;
import '../db/tables/base_columns.dart' show newUuid;
import 'audit.dart';
import 'settings_repository.dart';
import 'shift_repository.dart';

/// One cart line as stored on a held invoice.
class HeldLine {
  const HeldLine({
    required this.productId,
    required this.unitId,
    required this.quantity,
  });

  final String productId;
  final String unitId;
  final int quantity;

  Map<String, Object> toJson() =>
      {'p': productId, 'u': unitId, 'q': quantity};

  factory HeldLine.fromJson(Map<String, dynamic> j) => HeldLine(
        productId: j['p'] as String,
        unitId: j['u'] as String,
        quantity: j['q'] as int,
      );
}

class HeldInvoice {
  const HeldInvoice({
    required this.id,
    required this.number,
    required this.heldAt,
    required this.estimatedTotal,
    required this.lines,
  });

  final String id;
  final String number;
  final DateTime heldAt;
  final int estimatedTotal;
  final List<HeldLine> lines;
}

/// A line the cashier wants to take back, counted in base units.
class ReturnLineInput {
  const ReturnLineInput(this.invoiceItemId, this.quantityBase);

  final String invoiceItemId;
  final int quantityBase;
}

/// An invoice item with how much of it has already been returned.
class ReturnableItem {
  const ReturnableItem({
    required this.item,
    required this.productName,
    required this.returnedBase,
  });

  final InvoiceItem item;
  final String productName;
  final int returnedBase;

  int get remainingBase => item.quantityBase - returnedBase;
}

class InvoiceDetails {
  const InvoiceDetails(this.invoice, this.items);

  final Invoice invoice;
  final List<ReturnableItem> items;
}

/// The return asks for more than was sold, or for nothing.
class InvalidReturnException implements Exception {
  const InvalidReturnException(this.message);

  final String message;

  @override
  String toString() => 'InvalidReturnException($message)';
}

/// Not enough sellable stock at the moment of saving (it changed since the
/// item was added to the cart).
class InsufficientStockException implements Exception {
  const InsufficientStockException(this.productId, this.shortfallBase);

  final String productId;
  final int shortfallBase;

  @override
  String toString() => 'InsufficientStockException($productId, $shortfallBase)';
}

/// A unit price changed between the cart and saving.
class PriceChangedException implements Exception {
  const PriceChangedException();
}

/// Sales documents. P4-05 covers held invoices; the completed sale comes in
/// P4-07.
class SaleRepository {
  SaleRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Parks a cart as a held invoice. No stock is touched (D-027).
  Future<HeldInvoice> hold({
    required String shiftId,
    required String userId,
    required List<HeldLine> lines,
    required int estimatedTotal,
  }) {
    if (lines.isEmpty) throw ArgumentError('cannot hold an empty cart');
    return _db.transaction(() async {
      final shift = await (_db.select(_db.shifts)
            ..where((s) => s.id.equals(shiftId)))
          .getSingleOrNull();
      if (shift == null || shift.status != 'open') {
        throw ShiftNotOpenException(shiftId);
      }
      final now = _clock().toUtc();
      final number = 'H-${newUuid().substring(0, 8).toUpperCase()}';
      final row = await _db.into(_db.invoices).insertReturning(
            InvoicesCompanion.insert(
              invoiceNumber: number,
              shiftId: shiftId,
              status: const Value('held'),
              subtotal: Value(estimatedTotal),
              total: Value(estimatedTotal),
              createdBy: Value(userId),
              heldPayload: Value(jsonEncode([for (final l in lines) l.toJson()])),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await writeAudit(
        _db,
        action: 'invoice.hold',
        at: now,
        userId: userId,
        entityType: 'invoice',
        entityId: row.id,
        detailsJson: jsonEncode({'number': number, 'lines': lines.length}),
      );
      return _toHeld(row);
    });
  }

  HeldInvoice _toHeld(Invoice row) {
    final raw = jsonDecode(row.heldPayload ?? '[]') as List<dynamic>;
    return HeldInvoice(
      id: row.id,
      number: row.invoiceNumber,
      heldAt: row.createdAt,
      estimatedTotal: row.total,
      lines: [
        for (final j in raw) HeldLine.fromJson(j as Map<String, dynamic>),
      ],
    );
  }

  /// Held invoices of a shift, newest first.
  Future<List<HeldInvoice>> listHeld(String shiftId) async {
    final rows = await (_db.select(_db.invoices)
          ..where((i) =>
              i.shiftId.equals(shiftId) &
              i.status.equals('held') &
              i.deletedAt.isNull())
          ..orderBy([(i) => OrderingTerm.desc(i.createdAt)]))
        .get();
    return rows.map(_toHeld).toList();
  }

  Future<HeldInvoice> _take(String invoiceId, String action, String? userId) {
    return _db.transaction(() async {
      final row = await (_db.select(_db.invoices)
            ..where((i) =>
                i.id.equals(invoiceId) &
                i.status.equals('held') &
                i.deletedAt.isNull()))
          .getSingleOrNull();
      if (row == null) throw StateError('held invoice not found: $invoiceId');
      final now = _clock().toUtc();
      await (_db.update(_db.invoices)..where((i) => i.id.equals(invoiceId)))
          .write(InvoicesCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await writeAudit(
        _db,
        action: action,
        at: now,
        userId: userId,
        entityType: 'invoice',
        entityId: invoiceId,
        detailsJson: jsonEncode({'number': row.invoiceNumber}),
      );
      return _toHeld(row);
    });
  }

  /// Takes a held invoice back: it is soft-deleted (so it no longer blocks
  /// closing the shift) and its lines are returned to the caller.
  Future<HeldInvoice> resume(String invoiceId, {String? userId}) =>
      _take(invoiceId, 'invoice.resume', userId);

  /// Throws a held invoice away.
  Future<void> discard(String invoiceId, {String? userId}) async {
    await _take(invoiceId, 'invoice.discard_held', userId);
  }

  Future<String> _nextInvoiceNumber() async {
    final row = await _db.customSelect(
      'SELECT COALESCE(MAX(CAST(SUBSTR(invoice_number, 5) AS INTEGER)), 0) AS n '
      "FROM invoices WHERE invoice_number LIKE 'INV-%'",
      readsFrom: {_db.invoices},
    ).getSingle();
    return 'INV-${(row.read<int>('n') + 1).toString().padLeft(6, '0')}';
  }

  /// Completes a sale in ONE transaction (D-008, D-029): FEFO allocation,
  /// invoice + items (one per batch used), negative stock movements,
  /// payments, customer debt and audit. Any failure rolls everything back.
  Future<Invoice> complete({
    required String shiftId,
    required String userId,
    required List<HeldLine> lines,
    required PaymentPlan plan,
  }) {
    if (lines.isEmpty) throw ArgumentError('cannot sell an empty cart');
    // Defence in depth: the UI already validates, but the money rules must
    // hold even if a bug (or another caller) builds a bad plan.
    for (final l in lines) {
      if (l.quantity <= 0) throw ArgumentError.value(l.quantity, 'quantity', 'must be > 0');
    }
    if (plan.cash < 0 || plan.bank < 0 || plan.due < 0 || plan.discount < 0) {
      throw ArgumentError('negative amounts in the payment plan');
    }
    if (plan.subtotal <= 0 || plan.discount > plan.subtotal ||
        plan.total != plan.subtotal - plan.discount || plan.total <= 0) {
      throw ArgumentError('payment plan totals are inconsistent');
    }
    if (plan.cash + plan.bank + plan.due != plan.total) {
      throw ArgumentError('payment plan does not add up to the total');
    }
    if (plan.due > 0 && plan.customerId == null) {
      throw ArgumentError('credit needs a customer');
    }
    return _db.transaction(() async {
      final shift = await (_db.select(_db.shifts)
            ..where((x) => x.id.equals(shiftId)))
          .getSingleOrNull();
      if (shift == null || shift.status != 'open') {
        throw ShiftNotOpenException(shiftId);
      }
      final now = _clock().toUtc();

      // 1. price every line from the catalog and check it matches the plan
      final priced = <({HeldLine line, ProductUnit unit, ProductUnit base, int gross})>[];
      var subtotal = 0;
      for (final l in lines) {
        final unit = await (_db.select(_db.productUnits)
              ..where((u) =>
                  u.id.equals(l.unitId) &
                  u.productId.equals(l.productId) &
                  u.deletedAt.isNull()))
            .getSingleOrNull();
        if (unit == null || unit.salePrice == null) {
          throw const PriceChangedException();
        }
        final base = await (_db.select(_db.productUnits)
              ..where((u) =>
                  u.productId.equals(l.productId) &
                  u.factorToBase.equals(1) &
                  u.deletedAt.isNull()))
            .getSingle();
        final gross = unit.salePrice! * l.quantity;
        subtotal += gross;
        priced.add((line: l, unit: unit, base: base, gross: gross));
      }
      if (subtotal != plan.subtotal) throw const PriceChangedException();

      // 2. discount shared over the lines by amount (last line takes the rest)
      final lineDiscount = <int>[];
      var left = plan.discount;
      for (var i = 0; i < priced.length; i++) {
        final d = i == priced.length - 1
            ? left
            : (plan.discount * priced[i].gross * 2 + subtotal) ~/ (2 * subtotal);
        final capped = d > priced[i].gross ? priced[i].gross : d;
        lineDiscount.add(capped);
        left -= capped;
      }
      if (left > 0) throw ArgumentError('discount cannot be distributed');

      final number = await _nextInvoiceNumber();
      final invoice = await _db.into(_db.invoices).insertReturning(
            InvoicesCompanion.insert(
              invoiceNumber: number,
              shiftId: shiftId,
              status: const Value('completed'),
              customerId: Value(plan.customerId),
              subtotal: Value(plan.subtotal),
              discountTotal: Value(plan.discount),
              total: Value(plan.total),
              paidTotal: Value(plan.cash + plan.bank),
              dueAmount: Value(plan.due),
              issuedAt: Value(now),
              createdBy: Value(userId),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );

      // 3. FEFO per line, one invoice item + one movement per batch used
      for (var i = 0; i < priced.length; i++) {
        final p = priced[i];
        final requested = p.line.quantity * p.unit.factorToBase;
        final rows = await _db.customSelect(
          '''
SELECT b.id AS id, b.expiry_date AS expiry, s.qty AS qty, s.cost AS cost
FROM batches b JOIN v_batch_stock s ON s.batch_id = b.id
WHERE b.product_id = ? AND b.deleted_at IS NULL AND s.qty > 0
''',
          variables: [Variable.withString(p.line.productId)],
          readsFrom: {_db.batches, _db.stockMovements},
        ).get();
        final qtyOf = <String, int>{};
        final costOf = <String, int>{};
        final stocks = <BatchStock>[];
        for (final r in rows) {
          final id = r.read<String>('id');
          qtyOf[id] = r.read<int>('qty');
          costOf[id] = r.read<int>('cost');
          stocks.add(BatchStock(
            id: id,
            expiryDate: r.read<DateTime>('expiry'),
            availableBase: qtyOf[id]!,
          ));
        }
        final fefo = allocateFefo(
            batches: stocks, requestedBase: requested, today: now);
        if (!fefo.isComplete) {
          throw InsufficientStockException(p.line.productId, fefo.shortfallBase);
        }

        final lineNet = p.gross - lineDiscount[i];
        var grossLeft = p.gross;
        var discLeft = lineDiscount[i];
        for (var k = 0; k < fefo.allocations.length; k++) {
          final a = fefo.allocations[k];
          final last = k == fefo.allocations.length - 1;
          final itemGross = last
              ? grossLeft
              : (p.gross * a.quantityBase * 2 + requested) ~/ (2 * requested);
          final itemDisc = last
              ? discLeft
              : (lineDiscount[i] * a.quantityBase * 2 + requested) ~/
                  (2 * requested);
          grossLeft -= itemGross;
          discLeft -= itemDisc;

          final whole = a.quantityBase % p.unit.factorToBase == 0;
          final cost = costOfIssue(
            remainingCost: costOf[a.batchId]!,
            remainingQty: qtyOf[a.batchId]!,
            quantityBase: a.quantityBase,
          );
          await _db.into(_db.invoiceItems).insert(
                InvoiceItemsCompanion.insert(
                  invoiceId: invoice.id,
                  productId: p.line.productId,
                  batchId: a.batchId,
                  unitName: whole ? p.unit.name : p.base.name,
                  unitFactor: whole ? p.unit.factorToBase : 1,
                  quantityUnits:
                      whole ? a.quantityBase ~/ p.unit.factorToBase : a.quantityBase,
                  quantityBase: a.quantityBase,
                  unitPrice: whole
                      ? p.unit.salePrice!
                      : (itemGross + a.quantityBase ~/ 2) ~/ a.quantityBase,
                  discount: Value(itemDisc),
                  lineTotal: itemGross - itemDisc,
                  costAmount: Value(cost),
                ),
              );
          await _db.into(_db.stockMovements).insert(
                StockMovementsCompanion.insert(
                  batchId: a.batchId,
                  productId: p.line.productId,
                  type: 'sale',
                  quantityBase: -a.quantityBase,
                  costAmount: Value(-cost),
                  refType: const Value('invoice'),
                  refId: Value(invoice.id),
                  createdBy: Value(userId),
                ),
              );
        }
        assert(lineNet == p.gross - lineDiscount[i]);
      }

      // 4. money: what stays in the drawer / bank, then credit
      if (plan.cash > 0) {
        await _db.into(_db.payments).insert(PaymentsCompanion.insert(
              method: 'cash',
              amount: plan.cash,
              invoiceId: Value(invoice.id),
              customerId: Value(plan.customerId),
              shiftId: Value(shiftId),
              createdBy: Value(userId),
            ));
      }
      if (plan.bank > 0) {
        await _db.into(_db.payments).insert(PaymentsCompanion.insert(
              method: 'bank',
              amount: plan.bank,
              invoiceId: Value(invoice.id),
              customerId: Value(plan.customerId),
              shiftId: Value(shiftId),
              createdBy: Value(userId),
            ));
      }
      if (plan.due > 0) {
        await _db.into(_db.customerLedger).insert(
              CustomerLedgerCompanion.insert(
                customerId: plan.customerId!,
                type: 'invoice',
                amount: plan.due,
                refType: const Value('invoice'),
                refId: Value(invoice.id),
              ),
            );
      }

      await writeAudit(
        _db,
        action: 'invoice.complete',
        at: now,
        userId: userId,
        entityType: 'invoice',
        entityId: invoice.id,
        detailsJson: jsonEncode({
          'number': number,
          'total': plan.total,
          'discount': plan.discount,
          'cash': plan.cash,
          'bank': plan.bank,
          'due': plan.due,
        }),
      );
      return invoice;
    });
  }

  /// Finds a completed invoice by its number. `INV-000012`, `inv-12` and
  /// plain `12` all work.
  Future<InvoiceDetails?> findInvoice(String query) async {
    final digits = query.replaceAll(RegExp(r'[^0-9٠-٩۰-۹]'), '');
    final normalized = normalizeDigits(digits);
    if (normalized.isEmpty) return null;
    final number = 'INV-${int.parse(normalized).toString().padLeft(6, '0')}';
    final invoice = await (_db.select(_db.invoices)
          ..where((i) =>
              i.invoiceNumber.equals(number) &
              i.status.equals('completed') &
              i.deletedAt.isNull()))
        .getSingleOrNull();
    if (invoice == null) return null;
    final items = await (_db.select(_db.invoiceItems)
          ..where((i) => i.invoiceId.equals(invoice.id)))
        .get();
    final out = <ReturnableItem>[];
    for (final it in items) {
      final name = await (_db.select(_db.products)
            ..where((p) => p.id.equals(it.productId)))
          .map((p) => p.name)
          .getSingle();
      out.add(ReturnableItem(
        item: it,
        productName: name,
        returnedBase: (await _returned(it.id)).qty,
      ));
    }
    return InvoiceDetails(invoice, out);
  }

  Future<({int qty, int refund, int cost})> _returned(String itemId) async {
    final r = await _db.customSelect(
      'SELECT COALESCE(SUM(quantity_base), 0) AS q, '
      'COALESCE(SUM(refund_amount), 0) AS m, COALESCE(SUM(cost_amount), 0) AS c '
      'FROM sales_return_items WHERE invoice_item_id = ?',
      variables: [Variable.withString(itemId)],
      readsFrom: {_db.salesReturnItems},
    ).getSingle();
    return (qty: r.read<int>('q'), refund: r.read<int>('m'), cost: r.read<int>('c'));
  }

  /// Takes goods back in ONE transaction: stock returns to the ORIGINAL
  /// batch at its original cost (D-016), and the refund first reduces what
  /// the customer still owes on that invoice, the rest is paid out as a
  /// negative payment in the open shift (D-030).
  Future<SalesReturn> returnItems({
    required String invoiceId,
    required String shiftId,
    required String userId,
    required List<ReturnLineInput> lines,
    String? reason,
    String refundMethod = 'cash',
  }) {
    final wanted = lines.where((l) => l.quantityBase > 0).toList();
    if (wanted.isEmpty) {
      throw const InvalidReturnException('لم تُحدَّد كمية للإرجاع');
    }
    if (!paymentMethods.contains(refundMethod)) {
      throw ArgumentError.value(refundMethod, 'refundMethod');
    }
    return _db.transaction(() async {
      final shift = await (_db.select(_db.shifts)
            ..where((x) => x.id.equals(shiftId)))
          .getSingleOrNull();
      if (shift == null || shift.status != 'open') {
        throw ShiftNotOpenException(shiftId);
      }
      final invoice = await (_db.select(_db.invoices)
            ..where((i) =>
                i.id.equals(invoiceId) &
                i.status.equals('completed') &
                i.deletedAt.isNull()))
          .getSingleOrNull();
      if (invoice == null) {
        throw const InvalidReturnException('الفاتورة غير موجودة');
      }
      final now = _clock().toUtc();

      // phase 1: validate every line and work out refund and cost
      final plan = <({InvoiceItem item, int qty, int refund, int cost})>[];
      var totalRefund = 0;
      final seen = <String>{};
      for (final l in wanted) {
        if (!seen.add(l.invoiceItemId)) {
          throw const InvalidReturnException('سطر مكرر في المرتجع');
        }
        final item = await (_db.select(_db.invoiceItems)
              ..where((i) =>
                  i.id.equals(l.invoiceItemId) & i.invoiceId.equals(invoice.id)))
            .getSingleOrNull();
        if (item == null) {
          throw const InvalidReturnException('الصنف ليس من هذه الفاتورة');
        }
        final done = await _returned(item.id);
        final remaining = item.quantityBase - done.qty;
        if (l.quantityBase > remaining) {
          throw InvalidReturnException(
              'الكمية المرتجعة أكبر من المتبقي ($remaining)');
        }
        final last = l.quantityBase == remaining;
        // the last piece takes whatever is left, so rounding never leaks
        final refund = last
            ? item.lineTotal - done.refund
            : (item.lineTotal * l.quantityBase * 2 + item.quantityBase) ~/
                (2 * item.quantityBase);
        final cost = last
            ? item.costAmount - done.cost
            : (item.costAmount * l.quantityBase * 2 + item.quantityBase) ~/
                (2 * item.quantityBase);
        totalRefund += refund;
        plan.add((item: item, qty: l.quantityBase, refund: refund, cost: cost));
      }

      // phase 2: write (the return document is append-only, so its total
      // must be known before it is inserted)
      final ret = await _db.into(_db.salesReturns).insertReturning(
            SalesReturnsCompanion.insert(
              invoiceId: invoice.id,
              shiftId: Value(shiftId),
              reason: Value((reason == null || reason.trim().isEmpty)
                  ? null
                  : reason.trim()),
              totalRefund: Value(totalRefund),
              createdBy: Value(userId),
            ),
          );
      for (final p in plan) {
        await _db.into(_db.salesReturnItems).insert(
              SalesReturnItemsCompanion.insert(
                returnId: ret.id,
                invoiceItemId: p.item.id,
                batchId: p.item.batchId,
                productId: p.item.productId,
                quantityBase: p.qty,
                refundAmount: p.refund,
                costAmount: Value(p.cost),
              ),
            );
        await _db.into(_db.stockMovements).insert(
              StockMovementsCompanion.insert(
                batchId: p.item.batchId,
                productId: p.item.productId,
                type: 'return',
                quantityBase: p.qty,
                costAmount: Value(p.cost),
                refType: const Value('sales_return'),
                refId: Value(ret.id),
                createdBy: Value(userId),
              ),
            );
      }

      // credit invoice: the refund first cancels debt still open on it
      var cashOut = totalRefund;
      if (invoice.customerId != null && invoice.dueAmount > 0) {
        final reduced = await _db.customSelect(
          'SELECT COALESCE(-SUM(amount), 0) AS r FROM customer_ledger '
          "WHERE ref_type = 'invoice' AND ref_id = ? AND type = 'return'",
          variables: [Variable.withString(invoice.id)],
          readsFrom: {_db.customerLedger},
        ).getSingle();
        final outstanding = invoice.dueAmount - reduced.read<int>('r');
        final fromDebt = outstanding <= 0
            ? 0
            : (totalRefund < outstanding ? totalRefund : outstanding);
        if (fromDebt > 0) {
          await _db.into(_db.customerLedger).insert(
                CustomerLedgerCompanion.insert(
                  customerId: invoice.customerId!,
                  type: 'return',
                  amount: -fromDebt,
                  refType: const Value('invoice'),
                  refId: Value(invoice.id),
                ),
              );
          cashOut -= fromDebt;
        }
      }
      if (cashOut > 0) {
        await _db.into(_db.payments).insert(PaymentsCompanion.insert(
              method: refundMethod,
              amount: -cashOut,
              invoiceId: Value(invoice.id),
              customerId: Value(invoice.customerId),
              shiftId: Value(shiftId),
              note: const Value('مرتجع'),
              createdBy: Value(userId),
            ));
      }

      await writeAudit(
        _db,
        action: 'invoice.return',
        at: now,
        userId: userId,
        entityType: 'invoice',
        entityId: invoice.id,
        detailsJson: jsonEncode({
          'number': invoice.invoiceNumber,
          'refund': totalRefund,
          'paidOut': cashOut,
          'lines': wanted.length,
        }),
      );
      return (_db.select(_db.salesReturns)..where((r) => r.id.equals(ret.id)))
          .getSingle();
    });
  }

  /// Everything a printed receipt needs for a completed invoice. [change] is
  /// only known right after the sale.
  Future<ReceiptData?> receiptFor(String invoiceId, {int? change}) async {
    final inv = await (_db.select(_db.invoices)
          ..where((i) => i.id.equals(invoiceId) & i.deletedAt.isNull()))
        .getSingleOrNull();
    if (inv == null) return null;
    final items = await (_db.select(_db.invoiceItems)
          ..where((i) => i.invoiceId.equals(inv.id)))
        .get();
    final raw = <ReceiptLine>[];
    for (final it in items) {
      final name = await (_db.select(_db.products)
            ..where((p) => p.id.equals(it.productId)))
          .map((p) => p.name)
          .getSingle();
      raw.add(ReceiptLine(
        name: name,
        unitName: it.unitName,
        quantity: it.quantityUnits,
        unitPrice: it.unitPrice,
        total: it.lineTotal,
      ));
    }
    final pays = await (_db.select(_db.payments)
          ..where((p) => p.invoiceId.equals(inv.id) & p.amount.isBiggerThanValue(0)))
        .get();
    int sum(String m) =>
        pays.where((p) => p.method == m).fold(0, (a, p) => a + p.amount);
    final cashier = inv.createdBy == null
        ? null
        : await (_db.select(_db.users)..where((u) => u.id.equals(inv.createdBy!)))
            .map((u) => u.displayName)
            .getSingleOrNull();
    final customer = inv.customerId == null
        ? null
        : await (_db.select(_db.customers)
              ..where((c) => c.id.equals(inv.customerId!)))
            .map((c) => c.name)
            .getSingleOrNull();
    final settings = SettingsRepository(_db);
    return ReceiptData(
      pharmacyName: await settings.get(SettingKeys.pharmacyName) ?? 'الصيدلية',
      phone: await settings.get(SettingKeys.phone),
      footer: await settings.get(SettingKeys.receiptFooter),
      invoiceNumber: inv.invoiceNumber,
      issuedAt: inv.issuedAt ?? inv.createdAt,
      cashierName: cashier,
      customerName: customer,
      lines: mergeReceiptLines(raw),
      subtotal: inv.subtotal,
      discount: inv.discountTotal,
      total: inv.total,
      cash: sum('cash'),
      bank: sum('bank'),
      due: inv.dueAmount,
      change: change,
    );
  }
}
