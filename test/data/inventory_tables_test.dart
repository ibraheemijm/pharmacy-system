import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<(Product, Batch)> productWithBatch({int qty = 100}) async {
    final p = await db
        .into(db.products)
        .insertReturning(ProductsCompanion.insert(name: 'Panadol'));
    final b = await db.into(db.batches).insertReturning(
          BatchesCompanion.insert(
            productId: p.id,
            batchNumber: 'B1',
            expiryDate: DateTime.utc(2028, 1, 1),
            costTotal: 1000,
            qtyReceivedBase: qty,
          ),
        );
    return (p, b);
  }

  Future<void> move(Product p, Batch b, String type, int qty, int cost) =>
      db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
            batchId: b.id,
            productId: p.id,
            type: type,
            quantityBase: qty,
            costAmount: Value(cost),
          ));

  test('stock = sum of movements (purchase, sale, return)', () async {
    final (p, b) = await productWithBatch();
    await move(p, b, 'purchase', 100, 1000);
    await move(p, b, 'sale', -30, -300);
    await move(p, b, 'return', 5, 50);
    expect(await db.batchStock(b.id), 75);
    expect(await db.productStock(p.id), 75);
  });

  test('product stock sums several batches', () async {
    final (p, b1) = await productWithBatch();
    final b2 = await db.into(db.batches).insertReturning(
          BatchesCompanion.insert(
            productId: p.id,
            batchNumber: 'B2',
            expiryDate: DateTime.utc(2029, 1, 1),
            costTotal: 500,
            qtyReceivedBase: 50,
          ),
        );
    await move(p, b1, 'purchase', 100, 1000);
    await move(p, b2, 'purchase', 50, 500);
    await move(p, b1, 'sale', -10, -100);
    expect(await db.batchStock(b1.id), 90);
    expect(await db.batchStock(b2.id), 50);
    expect(await db.productStock(p.id), 140);
  });

  test('empty stock is zero', () async {
    final (p, b) = await productWithBatch();
    expect(await db.batchStock(b.id), 0);
    expect(await db.productStock(p.id), 0);
  });

  test('unknown movement type is rejected', () async {
    final (p, b) = await productWithBatch();
    await expectLater(move(p, b, 'bogus', 1, 0), throwsA(anything));
  });

  test('zero quantity movement is rejected', () async {
    final (p, b) = await productWithBatch();
    await expectLater(move(p, b, 'adjust', 0, 0), throwsA(anything));
  });

  test('batch received quantity must be positive', () async {
    final p = await db
        .into(db.products)
        .insertReturning(ProductsCompanion.insert(name: 'X'));
    await expectLater(
      db.into(db.batches).insert(BatchesCompanion.insert(
            productId: p.id,
            batchNumber: 'B',
            expiryDate: DateTime.utc(2028, 1, 1),
            costTotal: 0,
            qtyReceivedBase: 0,
          )),
      throwsA(anything),
    );
  });

  test('purchase with item links batch and supplier', () async {
    final s = await db
        .into(db.suppliers)
        .insertReturning(SuppliersCompanion.insert(name: 'S'));
    final purchase = await db.into(db.purchases).insertReturning(
          PurchasesCompanion.insert(
            supplierId: s.id,
            purchaseDate: DateTime.utc(2026, 12, 1),
            totalCost: const Value(1000),
          ),
        );
    final (p, b) = await productWithBatch();
    await db.into(db.purchaseItems).insert(PurchaseItemsCompanion.insert(
          purchaseId: purchase.id,
          productId: p.id,
          batchId: b.id,
          quantityBase: 100,
          lineCost: 1000,
        ));
    final items = await db.select(db.purchaseItems).get();
    expect(items.single.batchId, b.id);
    expect(purchase.status, 'received');
  });
}
