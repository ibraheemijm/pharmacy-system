import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/money.dart';
import '../../domain/search_text.dart';
import '../db/app_database.dart';
import 'audit.dart';
import 'shift_repository.dart' show ShiftNotOpenException;
import 'supplier_repository.dart' show InvalidPaymentException;

class CustomerInfo {
  const CustomerInfo(this.customer, this.balance);

  final Customer customer;

  /// What the customer owes us (credit ledger sum).
  final int balance;
}

class CustomerRepository {
  CustomerRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  Future<Customer> create({
    required String name,
    String? phone,
    int creditLimit = 0,
    String? userId,
  }) {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError.value(name, 'name', 'empty');
    if (creditLimit < 0) {
      throw ArgumentError.value(creditLimit, 'creditLimit', 'negative');
    }
    final p = (phone == null || phone.trim().isEmpty)
        ? null
        : normalizeDigits(phone.trim());
    return _db.transaction(() async {
      final c = await _db.into(_db.customers).insertReturning(
            CustomersCompanion.insert(
              name: n,
              phone: Value(p),
              creditLimit: Value(creditLimit),
            ),
          );
      await writeAudit(
        _db,
        action: 'customer.create',
        at: _clock().toUtc(),
        userId: userId,
        entityType: 'customer',
        entityId: c.id,
        detailsJson: jsonEncode({'name': n, 'creditLimit': creditLimit}),
      );
      return c;
    });
  }

  /// Customers whose name or phone contains [query] (Arabic-forgiving),
  /// each with the current balance. Empty query lists the first [limit].
  Future<List<CustomerInfo>> search(String query, {int limit = 20}) async {
    final key = normalizeSearch(query);
    final rows = await (_db.select(_db.customers)
          ..where((c) => c.deletedAt.isNull())
          ..orderBy([(c) => OrderingTerm.asc(c.name)]))
        .get();
    final out = <CustomerInfo>[];
    for (final c in rows) {
      final hay = normalizeSearch('${c.name} ${c.phone ?? ''}');
      if (key.isEmpty || key.split(' ').every(hay.contains)) {
        out.add(CustomerInfo(c, await _db.customerBalance(c.id)));
        if (out.length >= limit) break;
      }
    }
    return out;
  }

  Future<CustomerInfo?> byId(String id) async {
    final c = await (_db.select(_db.customers)
          ..where((x) => x.id.equals(id) & x.deletedAt.isNull()))
        .getSingleOrNull();
    return c == null ? null : CustomerInfo(c, await _db.customerBalance(id));
  }

  /// Ledger entries, newest first.
  Future<List<CustomerLedgerEntry>> statement(String customerId) =>
      (_db.select(_db.customerLedger)
            ..where((l) => l.customerId.equals(customerId))
            ..orderBy([(l) => OrderingTerm.desc(l.createdAt)]))
          .get();

  /// Collects a payment of the customer's debt. The money enters the open
  /// shift (cash goes to the drawer, bank to the bank figures) and reduces
  /// the customer ledger. Cannot exceed the debt (D-032).
  Future<void> receivePayment(
    String customerId, {
    required int amount,
    required String shiftId,
    String method = 'cash',
    String? note,
    String? userId,
  }) {
    if (amount <= 0) {
      throw const InvalidPaymentException('المبلغ يجب أن يكون أكبر من صفر');
    }
    if (method != 'cash' && method != 'bank') {
      throw ArgumentError.value(method, 'method');
    }
    return _db.transaction(() async {
      final shift = await (_db.select(_db.shifts)
            ..where((s) => s.id.equals(shiftId)))
          .getSingleOrNull();
      if (shift == null || shift.status != 'open') {
        throw ShiftNotOpenException(shiftId);
      }
      final info = await byId(customerId);
      if (info == null) throw StateError('customer not found: $customerId');
      if (amount > info.balance) {
        throw InvalidPaymentException(
            'المبلغ أكبر من الدين الحالي (${formatAmount(info.balance)})');
      }
      final n = note?.trim();
      final cleanNote = (n == null || n.isEmpty) ? null : n;
      await _db.into(_db.customerLedger).insert(CustomerLedgerCompanion.insert(
            customerId: customerId,
            type: 'payment',
            amount: -amount,
            refType: const Value('payment'),
            note: Value(cleanNote),
          ));
      await _db.into(_db.payments).insert(PaymentsCompanion.insert(
            method: method,
            amount: amount,
            customerId: Value(customerId),
            shiftId: Value(shiftId),
            note: Value(cleanNote ?? 'تسديد دين'),
            createdBy: Value(userId),
          ));
      await writeAudit(_db,
          action: 'customer.payment',
          at: _clock().toUtc(),
          userId: userId,
          entityType: 'customer',
          entityId: customerId,
          detailsJson: jsonEncode({'amount': amount, 'method': method}));
    });
  }
}
