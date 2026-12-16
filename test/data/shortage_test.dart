import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/shortage_repository.dart';

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 12, 16, 9);

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<String> product(String name, int min,
      {int stock = 0, DateTime? expiry, bool active = true}) async {
    final p = await db.into(db.products).insertReturning(ProductsCompanion.insert(
        name: name, minStock: Value(min), isActive: Value(active)));
    if (stock > 0) {
      final b = await db.into(db.batches).insertReturning(BatchesCompanion.insert(
            productId: p.id,
            batchNumber: 'B',
            expiryDate: expiry ?? DateTime.utc(2027, 6, 1),
            costTotal: stock,
            qtyReceivedBase: stock,
          ));
      await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
          batchId: b.id,
          productId: p.id,
          type: 'purchase',
          quantityBase: stock,
          costAmount: Value(stock),
          createdAt: Value(now.subtract(const Duration(days: 60)))));
      return b.id;
    }
    return p.id;
  }

  test('lists only products at or below their level, worst first', () async {
    await product('Fine', 10, stock: 50);
    await product('Low', 10, stock: 4);
    await product('Zero', 10);
    await product('NoLevel', 0);
    await product('Inactive', 10, active: false);
    final r = await ShortageRepository(db, clock: () => now).shortages();
    expect(r.map((e) => e.name), ['Zero', 'Low']);
    expect(r.first.suggested, 20);
    expect(r.last.suggested, 16);
  });

  test('expired stock does not count as available', () async {
    await product('Old', 10, stock: 50, expiry: DateTime.utc(2026, 12, 1));
    final r = await ShortageRepository(db, clock: () => now).shortages();
    expect(r.single.stock, 0);
  });

  test('recent sales raise the suggestion', () async {
    final batchId = await product('Hot', 10, stock: 40);
    final b = await db.select(db.batches).getSingle();
    expect(b.id, batchId);
    await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
        batchId: b.id,
        productId: b.productId,
        type: 'sale',
        quantityBase: -35,
        createdAt: Value(now.subtract(const Duration(days: 5)))));
    final r = await ShortageRepository(db, clock: () => now).shortages();
    expect(r.single.stock, 5);
    expect(r.single.sold30, 35);
    expect(r.single.suggested, 30); // max(21, 35/30*30=35)=35 - 5
  });
}
