import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/count_math.dart';
import '../db/app_database.dart';
import 'audit.dart';

class OpenCountExistsException implements Exception {
  @override
  String toString() => 'يوجد جرد مفتوح بالفعل';
}

class CountNotOpenException implements Exception {
  @override
  String toString() => 'هذا الجرد ليس مفتوحاً';
}

/// Stock of a batch is lower now than the shortage the count would remove.
class CountNegativeStockException implements Exception {
  CountNegativeStockException(this.productName, this.batchNumber);

  final String productName;
  final String batchNumber;

  @override
  String toString() =>
      'لا يمكن اعتماد الفرق: مخزون $productName (تشغيلة $batchNumber) لا يكفي';
}

class CountLine {
  const CountLine({
    required this.itemId,
    required this.productId,
    required this.batchId,
    required this.productName,
    required this.batchNumber,
    required this.expiry,
    required this.expected,
    required this.counted,
    required this.currentQty,
    required this.diffValue,
  });

  final String itemId;
  final String productId;
  final String batchId;
  final String productName;
  final String batchNumber;
  final DateTime expiry;

  /// Snapshot when the count started (base units).
  final int expected;
  final int? counted;
  final int currentQty;

  /// Signed value of the difference at batch cost; 0 when not counted.
  final int diffValue;

  /// counted - expected; null while not counted.
  int? get diff => counted == null ? null : counted! - expected;
}

class CountSummary {
  const CountSummary({
    required this.counted,
    required this.uncounted,
    required this.differing,
    required this.shortageValue,
    required this.surplusValue,
  });

  final int counted;
  final int uncounted;
  final int differing;

  /// Positive whole pounds of missing stock / found stock.
  final int shortageValue;
  final int surplusValue;

  int get net => surplusValue - shortageValue;
}

CountSummary summarizeCount(List<CountLine> lines) {
  var counted = 0, differing = 0, shortage = 0, surplus = 0;
  for (final l in lines) {
    if (l.counted == null) continue;
    counted++;
    if (l.diff != 0) differing++;
    if (l.diffValue < 0) shortage += -l.diffValue;
    if (l.diffValue > 0) surplus += l.diffValue;
  }
  return CountSummary(
    counted: counted,
    uncounted: lines.length - counted,
    differing: differing,
    shortageValue: shortage,
    surplusValue: surplus,
  );
}

/// Periodic stock count (P5-04): snapshot -> enter actual -> compare ->
/// approve (writes `count` movements, append-only, in one transaction).
class StockCountRepository {
  StockCountRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  Future<StockCount?> openCount() => (_db.select(_db.stockCounts)
        ..where((c) => c.status.equals('open') & c.deletedAt.isNull())
        ..limit(1))
      .getSingleOrNull();

  /// Starts a count over every batch that has stock (optionally only for
  /// [productIds]). Only one count may be open at a time.
  Future<StockCount> start({
    List<String>? productIds,
    String? note,
    String? userId,
  }) {
    return _db.transaction(() async {
      if (await openCount() != null) throw OpenCountExistsException();
      final rows = await _db.customSelect(
        '''
SELECT s.batch_id AS bid, s.product_id AS pid, s.qty AS qty
FROM v_batch_stock s
JOIN batches b ON b.id = s.batch_id AND b.deleted_at IS NULL
JOIN products p ON p.id = s.product_id AND p.deleted_at IS NULL
WHERE s.qty > 0
ORDER BY p.name, b.expiry_date
''',
        readsFrom: {_db.stockMovements, _db.batches, _db.products},
      ).get();
      final filter = productIds?.toSet();
      final picked = [
        for (final r in rows)
          if (filter == null || filter.contains(r.read<String>('pid'))) r,
      ];
      if (picked.isEmpty) {
        throw ArgumentError.value(productIds, 'productIds', 'nothing to count');
      }
      final count = await _db.into(_db.stockCounts).insertReturning(
            StockCountsCompanion.insert(
              note: Value((note == null || note.trim().isEmpty) ? null : note.trim()),
              createdBy: Value(userId),
            ),
          );
      for (final r in picked) {
        await _db.into(_db.stockCountItems).insert(
              StockCountItemsCompanion.insert(
                countId: count.id,
                batchId: r.read<String>('bid'),
                productId: r.read<String>('pid'),
                expectedQty: r.read<int>('qty'),
              ),
            );
      }
      await writeAudit(
        _db,
        action: 'stock.count.start',
        at: _clock(),
        userId: userId,
        entityType: 'stock_count',
        entityId: count.id,
        detailsJson: jsonEncode({'batches': picked.length}),
      );
      return count;
    });
  }

  /// Records the physical quantity of one sheet row (null clears it).
  Future<void> setCounted(String itemId, int? counted) async {
    if (counted != null && counted < 0) {
      throw ArgumentError.value(counted, 'counted', 'must be >= 0');
    }
    final item = await (_db.select(_db.stockCountItems)
          ..where((i) => i.id.equals(itemId)))
        .getSingle();
    final c = await (_db.select(_db.stockCounts)
          ..where((x) => x.id.equals(item.countId)))
        .getSingle();
    if (c.status != 'open') throw CountNotOpenException();
    await (_db.update(_db.stockCountItems)..where((i) => i.id.equals(itemId)))
        .write(StockCountItemsCompanion(
      countedQty: Value(counted),
      updatedAt: Value(_clock().toUtc()),
    ));
  }

  Future<List<CountLine>> lines(String countId) async {
    final rows = await _db.customSelect(
      '''
SELECT i.id AS iid, i.batch_id AS bid, i.product_id AS pid,
       i.expected_qty AS expected, i.counted_qty AS counted,
       p.name AS pname, b.batch_number AS bnum, b.expiry_date AS expiry,
       b.cost_total AS bcost, b.qty_received_base AS brecv,
       COALESCE(s.qty, 0) AS cur_qty, COALESCE(s.cost, 0) AS cur_cost
FROM stock_count_items i
JOIN products p ON p.id = i.product_id
JOIN batches b ON b.id = i.batch_id
LEFT JOIN v_batch_stock s ON s.batch_id = i.batch_id
WHERE i.count_id = ? AND i.deleted_at IS NULL
ORDER BY p.name, b.expiry_date
''',
      variables: [Variable.withString(countId)],
      readsFrom: {
        _db.stockCountItems,
        _db.products,
        _db.batches,
        _db.stockMovements,
      },
    ).get();
    return [
      for (final r in rows)
        () {
          final expected = r.read<int>('expected');
          final counted = r.readNullable<int>('counted');
          final curQty = r.read<int>('cur_qty');
          return CountLine(
            itemId: r.read<String>('iid'),
            productId: r.read<String>('pid'),
            batchId: r.read<String>('bid'),
            productName: r.read<String>('pname'),
            batchNumber: r.read<String>('bnum'),
            expiry: r.read<DateTime>('expiry').toUtc(),
            expected: expected,
            counted: counted,
            currentQty: curQty,
            diffValue: counted == null
                ? 0
                : countDeltaCost(
                    delta: counted - expected,
                    remainingQty: curQty,
                    remainingCost: r.read<int>('cur_cost'),
                    batchCostTotal: r.read<int>('bcost'),
                    batchQtyReceived: r.read<int>('brecv'),
                  ),
          );
        }(),
    ];
  }

  /// Approves the count: every counted row whose actual differs from the
  /// snapshot becomes one `count` movement valued at batch cost. Rows left
  /// uncounted are ignored. All-or-nothing; audited.
  Future<CountSummary> approve(String countId, {String? userId}) {
    return _db.transaction(() async {
      final c = await (_db.select(_db.stockCounts)
            ..where((x) => x.id.equals(countId)))
          .getSingle();
      if (c.status != 'open') throw CountNotOpenException();
      final now = _clock().toUtc();
      final all = await lines(countId);
      for (final l in all) {
        final d = l.diff;
        if (d == null || d == 0) continue;
        if (l.currentQty + d < 0) {
          throw CountNegativeStockException(l.productName, l.batchNumber);
        }
        final cost = await _costFor(l, d);
        await _db.into(_db.stockMovements).insert(
              StockMovementsCompanion.insert(
                batchId: l.batchId,
                productId: l.productId,
                type: 'count',
                quantityBase: d,
                costAmount: Value(cost),
                refType: const Value('stock_count'),
                refId: Value(countId),
                createdBy: Value(userId),
              ),
            );
      }
      final summary = summarizeCount(all);
      await (_db.update(_db.stockCounts)..where((x) => x.id.equals(countId)))
          .write(StockCountsCompanion(
        status: const Value('approved'),
        approvedAt: Value(now),
        approvedBy: Value(userId),
        updatedAt: Value(now),
      ));
      await writeAudit(
        _db,
        action: 'stock.count.approve',
        at: now,
        userId: userId,
        entityType: 'stock_count',
        entityId: countId,
        detailsJson: jsonEncode({
          'counted': summary.counted,
          'uncounted': summary.uncounted,
          'differing': summary.differing,
          'shortage': summary.shortageValue,
          'surplus': summary.surplusValue,
        }),
      );
      return summary;
    });
  }

  Future<int> _costFor(CountLine l, int delta) async {
    final r = await _db.customSelect(
      '''
SELECT b.cost_total AS bcost, b.qty_received_base AS brecv,
       COALESCE(s.qty, 0) AS q, COALESCE(s.cost, 0) AS c
FROM batches b LEFT JOIN v_batch_stock s ON s.batch_id = b.id
WHERE b.id = ?
''',
      variables: [Variable.withString(l.batchId)],
      readsFrom: {_db.batches, _db.stockMovements},
    ).getSingle();
    return countDeltaCost(
      delta: delta,
      remainingQty: r.read<int>('q'),
      remainingCost: r.read<int>('c'),
      batchCostTotal: r.read<int>('bcost'),
      batchQtyReceived: r.read<int>('brecv'),
    );
  }

  Future<void> cancel(String countId, {String? userId}) async {
    final c = await (_db.select(_db.stockCounts)
          ..where((x) => x.id.equals(countId)))
        .getSingle();
    if (c.status != 'open') throw CountNotOpenException();
    final now = _clock().toUtc();
    await (_db.update(_db.stockCounts)..where((x) => x.id.equals(countId)))
        .write(StockCountsCompanion(
      status: const Value('cancelled'),
      updatedAt: Value(now),
    ));
    await writeAudit(_db,
        action: 'stock.count.cancel',
        at: now,
        userId: userId,
        entityType: 'stock_count',
        entityId: countId);
  }
}
