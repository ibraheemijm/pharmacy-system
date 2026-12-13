import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';

void main() {
  late AppDatabase db;
  late ProductRepository repo;
  final today = DateTime.utc(2026, 12, 13);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = ProductRepository(db, clock: () => today);
  });
  tearDown(() => db.close());

  Future<Product> make(String name, String? ingredient,
      {int? price, int stock = 0, bool active = true}) async {
    final p = await repo.create(ProductInput(
      name: name,
      activeIngredient: ingredient,
      isActive: active,
      units: [UnitInput(name: 'علبة', factor: 1, salePrice: price)],
    ));
    if (stock > 0) {
      final b = await db.into(db.batches).insertReturning(
            BatchesCompanion.insert(
              productId: p.id,
              batchNumber: 'B',
              expiryDate: DateTime.utc(2099, 1, 1),
              costTotal: 1,
              qtyReceivedBase: stock,
            ),
          );
      await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
            batchId: b.id,
            productId: p.id,
            type: 'purchase',
            quantityBase: stock,
          ));
    }
    return p;
  }

  test('same ingredient: in stock first, then cheapest, excluding itself',
      () async {
    final src = await make('Panadol', 'Paracetamol', price: 500, stock: 5);
    await make('Adol', 'paracetamol', price: 300, stock: 5);
    await make('Cetamol', 'PARACETAMOL', price: 200, stock: 5);
    await make('Cheap but empty', 'Paracetamol', price: 100);
    await make('Ibuprofen', 'Ibuprofen', price: 50, stock: 5);
    final alts = await repo.alternatives(src.id, today: today);
    expect(alts.map((h) => h.product.name),
        ['Cetamol', 'Adol', 'Cheap but empty']);
  });

  test('Arabic spelling variants match; inactive ones are skipped', () async {
    final src = await make('بنادول', 'باراسيتامول', price: 10, stock: 1);
    await make('أدول', 'بـاراسيتامول', price: 5, stock: 1);
    await make('قديم', 'باراسيتامول', active: false);
    final alts = await repo.alternatives(src.id, today: today);
    expect(alts.map((h) => h.product.name), ['أدول']);
  });

  test('no ingredient or unknown product gives nothing', () async {
    final src = await make('NoIngredient', null);
    expect(await repo.alternatives(src.id), isEmpty);
    expect(await repo.alternatives('missing'), isEmpty);
  });
}
