import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import 'audit.dart';

class ExpiredBatch {
  const ExpiredBatch({
    required this.batchId,
    required this.productId,
    required this.productName,
    required this.batchNumber,
    required this.expiry,
    required this.qty,
    required this.cost,
  });

  final String batchId;
  final String productId;
  final String productName;
  final String batchNumber;
  final DateTime expiry;

  /// Remaining stock in base units.
  final int qty;

  /// Value of what is left at batch cost (whole pounds).
  final int cost;
}

class NotExpiredException implements Exception {
  @override
  String toString() => 'هذه التشغيلة غير منتهية أو لا مخزون فيها';
}

/// Writes expired stock off as `expiry_writeoff` movements at cost (P5-05).
class ExpiryWriteoffRepository {
  ExpiryWriteoffRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  DateTime _cutoff() {
    final t = _clock();
    return DateTime.utc(t.year, t.month, t.day);
  }

  /// Batches with stock whose expiry day is before today (a batch is sellable
  /// through its expiry day, so it is expired from the next day on).
  Future<List<ExpiredBatch>> expired() async {
    final rows = await _db.customSelect(
      '''
SELECT s.batch_id AS bid, s.product_id AS pid, s.qty AS qty, s.cost AS cost,
       p.name AS pname, b.batch_number AS bnum, b.expiry_date AS expiry
FROM v_batch_stock s
JOIN batches b ON b.id = s.batch_id AND b.deleted_at IS NULL
JOIN products p ON p.id = s.product_id
WHERE s.qty > 0 AND b.expiry_date < ?
ORDER BY b.expiry_date, p.name
''',
      variables: [Variable.withDateTime(_cutoff())],
      readsFrom: {_db.stockMovements, _db.batches, _db.products},
    ).get();
    return [
      for (final r in rows)
        ExpiredBatch(
          batchId: r.read<String>('bid'),
          productId: r.read<String>('pid'),
          productName: r.read<String>('pname'),
          batchNumber: r.read<String>('bnum'),
          expiry: r.read<DateTime>('expiry').toUtc(),
          qty: r.read<int>('qty'),
          cost: r.read<int>('cost'),
        ),
    ];
  }

  /// Writes off everything left in each given batch. All-or-nothing; returns
  /// the total cost written off.
  Future<int> writeOff(List<String> batchIds, {String? userId}) {
    if (batchIds.isEmpty) {
      throw ArgumentError.value(batchIds, 'batchIds', 'empty');
    }
    return _db.transaction(() async {
      final byId = {for (final e in await expired()) e.batchId: e};
      final now = _clock().toUtc();
      var total = 0;
      for (final id in batchIds.toSet()) {
        final e = byId[id];
        if (e == null) throw NotExpiredException();
        await _db.into(_db.stockMovements).insert(
              StockMovementsCompanion.insert(
                batchId: e.batchId,
                productId: e.productId,
                type: 'expiry_writeoff',
                quantityBase: -e.qty,
                costAmount: Value(-e.cost),
                refType: const Value('batch'),
                refId: Value(e.batchId),
                createdBy: Value(userId),
              ),
            );
        total += e.cost;
      }
      await writeAudit(
        _db,
        action: 'stock.expiry_writeoff',
        at: now,
        userId: userId,
        entityType: 'batch',
        detailsJson: jsonEncode({
          'batches': batchIds.toSet().length,
          'cost': total,
        }),
      );
      return total;
    });
  }
}
