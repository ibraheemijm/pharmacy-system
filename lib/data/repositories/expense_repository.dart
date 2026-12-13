import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import 'audit.dart';
import 'shift_repository.dart';

/// Drawer expenses. They belong to an OPEN shift; voiding is a soft delete
/// and is only possible while that shift is still open (D-007, D-020).
class ExpenseRepository {
  ExpenseRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  Future<bool> _isOpen(String? shiftId) async {
    if (shiftId == null) return false;
    final shift = await (_db.select(_db.shifts)
          ..where((s) => s.id.equals(shiftId)))
        .getSingleOrNull();
    return shift != null && shift.status == 'open';
  }

  Future<Expense> add({
    required String shiftId,
    required String category,
    required int amount,
    required String userId,
    String? note,
  }) {
    final cat = category.trim();
    if (cat.isEmpty) throw ArgumentError.value(category, 'category', 'empty');
    if (amount <= 0) throw ArgumentError.value(amount, 'amount', 'must be > 0');
    return _db.transaction(() async {
      if (!await _isOpen(shiftId)) throw ShiftNotOpenException(shiftId);
      final now = _clock().toUtc();
      final cleanNote =
          (note == null || note.trim().isEmpty) ? null : note.trim();
      final expense = await _db.into(_db.expenses).insertReturning(
            ExpensesCompanion.insert(
              category: cat,
              amount: amount,
              shiftId: Value(shiftId),
              note: Value(cleanNote),
              createdBy: Value(userId),
            ),
          );
      await writeAudit(
        _db,
        action: 'expense.create',
        at: now,
        userId: userId,
        entityType: 'expense',
        entityId: expense.id,
        detailsJson: jsonEncode({'category': cat, 'amount': amount}),
      );
      return expense;
    });
  }

  Future<void> voidExpense({
    required String expenseId,
    required String userId,
  }) {
    return _db.transaction(() async {
      final expense = await (_db.select(_db.expenses)
            ..where((e) => e.id.equals(expenseId) & e.deletedAt.isNull()))
          .getSingleOrNull();
      if (expense == null) throw StateError('expense not found: $expenseId');
      if (!await _isOpen(expense.shiftId)) {
        throw ShiftNotOpenException(expense.shiftId ?? '');
      }
      final now = _clock().toUtc();
      await (_db.update(_db.expenses)..where((e) => e.id.equals(expenseId)))
          .write(ExpensesCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await writeAudit(
        _db,
        action: 'expense.void',
        at: now,
        userId: userId,
        entityType: 'expense',
        entityId: expenseId,
        detailsJson:
            jsonEncode({'category': expense.category, 'amount': expense.amount}),
      );
    });
  }

  Future<List<Expense>> forShift(String shiftId) {
    return (_db.select(_db.expenses)
          ..where((e) => e.shiftId.equals(shiftId) & e.deletedAt.isNull())
          ..orderBy([(e) => OrderingTerm.asc(e.createdAt)]))
        .get();
  }
}
