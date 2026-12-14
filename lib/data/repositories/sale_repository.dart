import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/tables/base_columns.dart' show newUuid;
import 'audit.dart';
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
}
