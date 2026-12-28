import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/shift_math.dart';
import '../db/app_database.dart';
import 'audit.dart';

class ShiftAlreadyOpenException implements Exception {
  const ShiftAlreadyOpenException(this.shiftId);

  final String shiftId;

  @override
  String toString() => 'ShiftAlreadyOpenException($shiftId)';
}

/// The user has no open shift (sales are not allowed).
class NoOpenShiftException implements Exception {
  const NoOpenShiftException();

  @override
  String toString() => 'NoOpenShiftException';
}

/// The shift does not exist, or is already closed.
class ShiftNotOpenException implements Exception {
  const ShiftNotOpenException(this.shiftId);

  final String shiftId;

  @override
  String toString() => 'ShiftNotOpenException($shiftId)';
}

/// A shift cannot close while it still has held invoices (D-020).
class HeldInvoicesException implements Exception {
  const HeldInvoicesException(this.count);

  final int count;

  @override
  String toString() => 'HeldInvoicesException($count)';
}

/// Money figures of one shift, all derived from the ledgers (D-020).
class ShiftFigures {
  const ShiftFigures({
    required this.openingCash,
    required this.cashReceived,
    required this.cashRefunded,
    required this.expenses,
    required this.bankNet,
    required this.salesCount,
    required this.salesTotal,
  });

  final int openingCash;
  final int cashReceived;
  final int cashRefunded;
  final int expenses;

  /// Bank transfers received minus refunded (not part of the drawer).
  final int bankNet;
  final int salesCount;
  final int salesTotal;

  int get expectedCash => openingCash + cashReceived - cashRefunded - expenses;
}

class ShiftClosing {
  const ShiftClosing({
    required this.shift,
    required this.figures,
    required this.summary,
  });

  final Shift shift;
  final ShiftFigures figures;
  final ShiftSummary summary;
}

class ShiftRepository {
  ShiftRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  Future<Shift> _byId(String id) =>
      (_db.select(_db.shifts)..where((s) => s.id.equals(id))).getSingle();

  /// The user's open shift, or null.
  Future<Shift?> currentShift(String userId) {
    return (_db.select(_db.shifts)
          ..where((s) =>
              s.userId.equals(userId) &
              s.status.equals('open') &
              s.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
  }

  /// Every sale must call this first (D-020).
  Future<Shift> requireOpenShift(String userId) async {
    final shift = await currentShift(userId);
    if (shift == null) throw const NoOpenShiftException();
    return shift;
  }

  Future<Shift> openShift({
    required String userId,
    required int openingCash,
  }) {
    if (openingCash < 0) {
      throw ArgumentError.value(openingCash, 'openingCash', 'negative');
    }
    return _db.transaction(() async {
      final existing = await currentShift(userId);
      if (existing != null) throw ShiftAlreadyOpenException(existing.id);
      final now = _clock().toUtc();
      final shift = await _db.into(_db.shifts).insertReturning(
            ShiftsCompanion.insert(
              userId: userId,
              openedAt: now,
              openingCash: Value(openingCash),
            ),
          );
      await writeAudit(
        _db,
        action: 'shift.open',
        at: now,
        userId: userId,
        entityType: 'shift',
        entityId: shift.id,
        detailsJson: jsonEncode({'openingCash': openingCash}),
      );
      return shift;
    });
  }

  Future<int> heldInvoiceCount(String shiftId) async {
    final row = await _db.customSelect(
      '''
SELECT COUNT(*) AS c FROM invoices
WHERE shift_id = ? AND status = 'held' AND deleted_at IS NULL
''',
      variables: [Variable.withString(shiftId)],
      readsFrom: {_db.invoices},
    ).getSingle();
    return row.read<int>('c');
  }

  Future<ShiftFigures> figures(String shiftId) async {
    final shift = await _byId(shiftId);
    final pay = await _db.customSelect(
      '''
SELECT
  COALESCE(SUM(CASE WHEN method = 'cash' AND amount > 0 THEN amount END), 0) AS cash_in,
  COALESCE(SUM(CASE WHEN method = 'cash' AND amount < 0 THEN -amount END), 0) AS cash_out,
  COALESCE(SUM(CASE WHEN method = 'bank' THEN amount END), 0) AS bank_net
FROM payments WHERE shift_id = ?
''',
      variables: [Variable.withString(shiftId)],
      readsFrom: {_db.payments},
    ).getSingle();
    final exp = await _db.customSelect(
      '''
SELECT COALESCE(SUM(amount), 0) AS e FROM expenses
WHERE shift_id = ? AND deleted_at IS NULL
''',
      variables: [Variable.withString(shiftId)],
      readsFrom: {_db.expenses},
    ).getSingle();
    final sales = await _db.customSelect(
      '''
SELECT COUNT(*) AS c, COALESCE(SUM(total), 0) AS t FROM invoices
WHERE shift_id = ? AND status = 'completed' AND deleted_at IS NULL
''',
      variables: [Variable.withString(shiftId)],
      readsFrom: {_db.invoices},
    ).getSingle();
    return ShiftFigures(
      openingCash: shift.openingCash,
      cashReceived: pay.read<int>('cash_in'),
      cashRefunded: pay.read<int>('cash_out'),
      expenses: exp.read<int>('e'),
      bankNet: pay.read<int>('bank_net'),
      salesCount: sales.read<int>('c'),
      salesTotal: sales.read<int>('t'),
    );
  }

  /// Closes the shift with the cashier's counted cash. Everything happens in
  /// one transaction, so a failure leaves the shift open.
  Future<ShiftClosing> closeShift({
    required String shiftId,
    required int countedCash,
    required String closedByUserId,
    String? notes,
  }) {
    if (countedCash < 0) {
      throw ArgumentError.value(countedCash, 'countedCash', 'negative');
    }
    return _db.transaction(() async {
      final shift = await _byId(shiftId);
      if (shift.status != 'open') throw ShiftNotOpenException(shiftId);
      final held = await heldInvoiceCount(shiftId);
      if (held > 0) throw HeldInvoicesException(held);

      final f = await figures(shiftId);
      final summary = reconcileShift(
        openingCash: shift.openingCash,
        cashReceived: f.cashReceived,
        cashRefunded: f.cashRefunded,
        expenses: f.expenses,
        countedCash: countedCash,
      );
      final now = _clock().toUtc();
      final cleanNotes = (notes == null || notes.trim().isEmpty)
          ? null
          : notes.trim();
      await (_db.update(_db.shifts)..where((s) => s.id.equals(shiftId))).write(
        ShiftsCompanion(
          closedAt: Value(now),
          expectedCash: Value(summary.expectedCash),
          countedCash: Value(countedCash),
          difference: Value(summary.difference),
          status: const Value('closed'),
          notes: Value(cleanNotes),
          updatedAt: Value(now),
        ),
      );
      await writeAudit(
        _db,
        action: 'shift.close',
        at: now,
        userId: closedByUserId,
        entityType: 'shift',
        entityId: shiftId,
        detailsJson: jsonEncode({
          'expected': summary.expectedCash,
          'counted': countedCash,
          'difference': summary.difference,
        }),
      );
      return ShiftClosing(
        shift: await _byId(shiftId),
        figures: f,
        summary: summary,
      );
    });
  }
}
