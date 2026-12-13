import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/units.dart';
import '../db/app_database.dart';
import 'audit.dart';

class PurchaseLineInput {
  const PurchaseLineInput({
    required this.productId,
    required this.unitId,
    required this.quantity,
    required this.batchNumber,
    required this.expiryDate,
    required this.lineCost,
  });

  final String productId;

  /// One of the product's units; [quantity] is counted in this unit.
  final String unitId;
  final int quantity;
  final String batchNumber;
  final DateTime expiryDate;

  /// Total cost of the whole line in whole pounds (D-021).
  final int lineCost;
}

class PurchaseInput {
  const PurchaseInput({
    this.supplierId,
    this.supplierName,
    this.invoiceNumber,
    this.paidAmount = 0,
    this.notes,
    required this.lines,
  });

  /// Either an existing supplier id or a name (found or created).
  final String? supplierId;
  final String? supplierName;
  final String? invoiceNumber;

  /// Paid to the supplier now; the rest becomes a debt in the supplier ledger.
  final int paidAmount;
  final String? notes;
  final List<PurchaseLineInput> lines;
}

class PurchaseResult {
  const PurchaseResult(this.purchase, this.batchIds);

  final Purchase purchase;
  final List<String> batchIds;
}

/// Receives goods from a supplier: purchase document, batches, stock
/// movements and the supplier ledger, all in ONE transaction (P5-02).
class PurchaseRepository {
  PurchaseRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  String? _clean(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();

  Future<PurchaseResult> receive(PurchaseInput input, {String? userId}) {
    if (input.lines.isEmpty) {
      throw ArgumentError.value(input.lines, 'lines', 'at least one line');
    }
    final supplierName = _clean(input.supplierName);
    if (_clean(input.supplierId) == null && supplierName == null) {
      throw ArgumentError.value(null, 'supplier', 'supplier is required');
    }
    if (input.paidAmount < 0) {
      throw ArgumentError.value(input.paidAmount, 'paidAmount', 'negative');
    }
    var total = 0;
    for (final l in input.lines) {
      if (l.quantity <= 0) {
        throw ArgumentError.value(l.quantity, 'quantity', 'must be > 0');
      }
      if (l.lineCost < 0) {
        throw ArgumentError.value(l.lineCost, 'lineCost', 'negative');
      }
      if (l.batchNumber.trim().isEmpty) {
        throw ArgumentError.value(l.batchNumber, 'batchNumber', 'empty');
      }
      total += l.lineCost;
    }
    if (input.paidAmount > total) {
      throw ArgumentError.value(
          input.paidAmount, 'paidAmount', 'more than the total');
    }

    return _db.transaction(() async {
      final now = _clock().toUtc();
      final today = DateTime.utc(now.year, now.month, now.day);

      // supplier
      String supplierId;
      final givenId = _clean(input.supplierId);
      if (givenId != null) {
        final s = await (_db.select(_db.suppliers)
              ..where((x) => x.id.equals(givenId) & x.deletedAt.isNull()))
            .getSingleOrNull();
        if (s == null) throw StateError('supplier not found: $givenId');
        supplierId = s.id;
      } else {
        final existing = await (_db.select(_db.suppliers)
              ..where(
                  (x) => x.name.equals(supplierName!) & x.deletedAt.isNull()))
            .getSingleOrNull();
        supplierId = existing?.id ??
            (await _db.into(_db.suppliers).insertReturning(
                  SuppliersCompanion.insert(name: supplierName!),
                ))
                .id;
      }

      // validate lines against the catalog before writing anything
      final resolved = <({PurchaseLineInput line, int qtyBase})>[];
      for (final l in input.lines) {
        final unit = await (_db.select(_db.productUnits)
              ..where((u) =>
                  u.id.equals(l.unitId) &
                  u.productId.equals(l.productId) &
                  u.deletedAt.isNull()))
            .getSingleOrNull();
        if (unit == null) {
          throw ArgumentError.value(l.unitId, 'unitId', 'not a unit of product');
        }
        final product = await (_db.select(_db.products)
              ..where((p) => p.id.equals(l.productId) & p.deletedAt.isNull()))
            .getSingleOrNull();
        if (product == null) {
          throw ArgumentError.value(l.productId, 'productId', 'unknown');
        }
        final expiry = DateTime.utc(
            l.expiryDate.year, l.expiryDate.month, l.expiryDate.day);
        if (expiry.isBefore(today)) {
          throw ArgumentError.value(
              l.expiryDate, 'expiryDate', 'already expired');
        }
        resolved.add((line: l, qtyBase: toBase(l.quantity, unit.factorToBase)));
      }

      final purchase = await _db.into(_db.purchases).insertReturning(
            PurchasesCompanion.insert(
              supplierId: supplierId,
              purchaseDate: now,
              invoiceNumber: Value(_clean(input.invoiceNumber)),
              totalCost: Value(total),
              paidAmount: Value(input.paidAmount),
              notes: Value(_clean(input.notes)),
              createdBy: Value(userId),
            ),
          );

      final batchIds = <String>[];
      for (final r in resolved) {
        final l = r.line;
        final expiry = DateTime.utc(
            l.expiryDate.year, l.expiryDate.month, l.expiryDate.day);
        final batch = await _db.into(_db.batches).insertReturning(
              BatchesCompanion.insert(
                productId: l.productId,
                batchNumber: l.batchNumber.trim(),
                expiryDate: expiry,
                costTotal: l.lineCost,
                qtyReceivedBase: r.qtyBase,
                supplierId: Value(supplierId),
                purchaseId: Value(purchase.id),
              ),
            );
        batchIds.add(batch.id);
        await _db.into(_db.purchaseItems).insert(
              PurchaseItemsCompanion.insert(
                purchaseId: purchase.id,
                productId: l.productId,
                batchId: batch.id,
                quantityBase: r.qtyBase,
                lineCost: l.lineCost,
              ),
            );
        await _db.into(_db.stockMovements).insert(
              StockMovementsCompanion.insert(
                batchId: batch.id,
                productId: l.productId,
                type: 'purchase',
                quantityBase: r.qtyBase,
                costAmount: Value(l.lineCost),
                refType: const Value('purchase'),
                refId: Value(purchase.id),
                createdBy: Value(userId),
              ),
            );
      }

      // supplier ledger: + what we owe for the goods, - what we paid now
      if (total > 0) {
        await _db.into(_db.supplierLedger).insert(
              SupplierLedgerCompanion.insert(
                supplierId: supplierId,
                type: 'invoice',
                amount: total,
                refType: const Value('purchase'),
                refId: Value(purchase.id),
              ),
            );
      }
      if (input.paidAmount > 0) {
        await _db.into(_db.supplierLedger).insert(
              SupplierLedgerCompanion.insert(
                supplierId: supplierId,
                type: 'payment',
                amount: -input.paidAmount,
                refType: const Value('purchase'),
                refId: Value(purchase.id),
              ),
            );
      }

      await writeAudit(
        _db,
        action: 'purchase.receive',
        at: now,
        userId: userId,
        entityType: 'purchase',
        entityId: purchase.id,
        detailsJson: jsonEncode({
          'supplier': supplierId,
          'lines': input.lines.length,
          'total': total,
          'paid': input.paidAmount,
        }),
      );
      return PurchaseResult(purchase, batchIds);
    });
  }
}
