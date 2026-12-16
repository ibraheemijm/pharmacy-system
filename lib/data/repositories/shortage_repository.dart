import 'package:drift/drift.dart';

import '../../domain/reorder_math.dart';
import '../db/app_database.dart';

class ShortageItem {
  const ShortageItem({
    required this.productId,
    required this.name,
    required this.minStock,
    required this.stock,
    required this.sold30,
    required this.suggested,
  });

  final String productId;
  final String name;

  /// Reorder level, sellable stock, and net sales of the last 30 days, all in
  /// base units.
  final int minStock;
  final int stock;
  final int sold30;
  final int suggested;
}

/// Products at or below their reorder level, with a purchase suggestion (P5-06).
class ShortageRepository {
  ShortageRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  Future<List<ShortageItem>> shortages() async {
    final now = _clock();
    final today = DateTime.utc(now.year, now.month, now.day);
    final since = now.toUtc().subtract(const Duration(days: 30));
    final rows = await _db.customSelect(
      '''
SELECT p.id AS pid, p.name AS name, p.min_stock AS min_stock,
  COALESCE((SELECT SUM(s.qty) FROM v_batch_stock s
            JOIN batches b ON b.id = s.batch_id
            WHERE s.product_id = p.id AND s.qty > 0
              AND b.deleted_at IS NULL AND b.expiry_date >= ?), 0) AS stock,
  COALESCE((SELECT -SUM(m.quantity_base) FROM stock_movements m
            WHERE m.product_id = p.id AND m.type IN ('sale', 'return')
              AND m.created_at >= ?), 0) AS sold
FROM products p
WHERE p.deleted_at IS NULL AND p.is_active = 1 AND p.min_stock > 0
''',
      variables: [Variable.withDateTime(today), Variable.withDateTime(since)],
      readsFrom: {_db.products, _db.batches, _db.stockMovements},
    ).get();
    final out = <ShortageItem>[];
    for (final r in rows) {
      final min = r.read<int>('min_stock');
      final stock = r.read<int>('stock');
      if (stock > min) continue;
      final sold = r.read<int>('sold');
      out.add(ShortageItem(
        productId: r.read<String>('pid'),
        name: r.read<String>('name'),
        minStock: min,
        stock: stock,
        sold30: sold,
        suggested: suggestedOrder(minStock: min, stock: stock, sold: sold),
      ));
    }
    out.sort((a, b) {
      final ra = a.stock / a.minStock, rb = b.stock / b.minStock;
      final c = ra.compareTo(rb);
      return c != 0 ? c : a.name.compareTo(b.name);
    });
    return out;
  }
}
