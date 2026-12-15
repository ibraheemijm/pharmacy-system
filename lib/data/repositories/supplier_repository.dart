import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/money.dart';
import '../../domain/search_text.dart';
import '../db/app_database.dart';
import 'audit.dart';

class SupplierInfo {
  const SupplierInfo(this.supplier, this.balance);

  final Supplier supplier;

  /// What we owe the supplier (ledger sum).
  final int balance;
}

/// A payment that is zero, negative or larger than the open debt.
class InvalidPaymentException implements Exception {
  const InvalidPaymentException(this.message);

  final String message;

  @override
  String toString() => 'InvalidPaymentException($message)';
}

class SupplierRepository {
  SupplierRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  String? _clean(String? v) {
    final t = v?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  Future<Supplier> create({
    required String name,
    String? phone,
    String? notes,
    String? userId,
  }) {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError.value(name, 'name', 'empty');
    return _db.transaction(() async {
      final s = await _db.into(_db.suppliers).insertReturning(
            SuppliersCompanion.insert(
              name: n,
              phone: Value(_phoneOrNull(phone)),
              notes: Value(_clean(notes)),
            ),
          );
      await writeAudit(_db,
          action: 'supplier.create',
          at: _clock().toUtc(),
          userId: userId,
          entityType: 'supplier',
          entityId: s.id,
          detailsJson: jsonEncode({'name': n}));
      return s;
    });
  }

  String? _phoneOrNull(String? p) {
    final t = _clean(p);
    return t == null ? null : normalizeDigits(t);
  }

  Future<Supplier> update(
    String id, {
    required String name,
    String? phone,
    String? notes,
    String? userId,
  }) {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError.value(name, 'name', 'empty');
    return _db.transaction(() async {
      final now = _clock().toUtc();
      final count = await (_db.update(_db.suppliers)
            ..where((s) => s.id.equals(id) & s.deletedAt.isNull()))
          .write(SuppliersCompanion(
        name: Value(n),
        phone: Value(_phoneOrNull(phone)),
        notes: Value(_clean(notes)),
        updatedAt: Value(now),
      ));
      if (count == 0) throw StateError('supplier not found: $id');
      await writeAudit(_db,
          action: 'supplier.update',
          at: now,
          userId: userId,
          entityType: 'supplier',
          entityId: id,
          detailsJson: jsonEncode({'name': n}));
      return (_db.select(_db.suppliers)..where((s) => s.id.equals(id))).getSingle();
    });
  }

  /// Suppliers matching [query] (name or phone, Arabic-forgiving) with their
  /// balances; those we owe most come first.
  Future<List<SupplierInfo>> search(String query) async {
    final key = normalizeSearch(query);
    final rows = await (_db.select(_db.suppliers)
          ..where((s) => s.deletedAt.isNull()))
        .get();
    final out = <SupplierInfo>[];
    for (final s in rows) {
      final hay = normalizeSearch('${s.name} ${s.phone ?? ''}');
      if (key.isEmpty || key.split(' ').every(hay.contains)) {
        out.add(SupplierInfo(s, await _db.supplierBalance(s.id)));
      }
    }
    out.sort((a, b) {
      final byDebt = b.balance.compareTo(a.balance);
      return byDebt != 0 ? byDebt : a.supplier.name.compareTo(b.supplier.name);
    });
    return out;
  }

  /// Ledger entries, newest first.
  Future<List<SupplierLedgerEntry>> statement(String supplierId) =>
      (_db.select(_db.supplierLedger)
            ..where((l) => l.supplierId.equals(supplierId))
            ..orderBy([(l) => OrderingTerm.desc(l.createdAt)]))
          .get();

  /// Pays the supplier. Prepayment is not supported (D-032): the amount can
  /// not exceed what we owe. The money is NOT taken from the shift drawer
  /// (D-025): it is the owner's money.
  Future<void> pay(
    String supplierId, {
    required int amount,
    String? note,
    String? userId,
  }) {
    if (amount <= 0) {
      throw const InvalidPaymentException('المبلغ يجب أن يكون أكبر من صفر');
    }
    return _db.transaction(() async {
      final s = await (_db.select(_db.suppliers)
            ..where((x) => x.id.equals(supplierId) & x.deletedAt.isNull()))
          .getSingleOrNull();
      if (s == null) throw StateError('supplier not found: $supplierId');
      final balance = await _db.supplierBalance(supplierId);
      if (amount > balance) {
        throw InvalidPaymentException(
            'المبلغ أكبر من الدين الحالي (${formatAmount(balance)})');
      }
      await _db.into(_db.supplierLedger).insert(SupplierLedgerCompanion.insert(
            supplierId: supplierId,
            type: 'payment',
            amount: -amount,
            refType: const Value('payment'),
            note: Value(_clean(note)),
          ));
      await writeAudit(_db,
          action: 'supplier.pay',
          at: _clock().toUtc(),
          userId: userId,
          entityType: 'supplier',
          entityId: supplierId,
          detailsJson: jsonEncode({'amount': amount}));
    });
  }
}
