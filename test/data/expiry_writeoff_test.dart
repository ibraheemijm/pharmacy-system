import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/expiry_writeoff_repository.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/data/repositories/purchase_repository.dart';

void main() {
  late AppDatabase db;
  late String batchId;
  final bought = DateTime.utc(2026, 12, 15, 9);

  ExpiryWriteoffRepository at(DateTime now) =>
      ExpiryWriteoffRepository(db, clock: () => now);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final products = ProductRepository(db, clock: () => bought);
    final p = await products.create(const ProductInput(
      name: 'Panadol',
      units: [UnitInput(name: 'حبة', factor: 1)],
    ));
    final units = (await products.details(p.id))!.units;
    final r = await PurchaseRepository(db, clock: () => bought).receive(
      PurchaseInput(supplierName: 'S', lines: [
        PurchaseLineInput(
          productId: p.id,
          unitId: units.single.id,
          quantity: 100,
          batchNumber: 'B1',
          expiryDate: DateTime.utc(2027, 1, 10),
          lineCost: 700,
        ),
      ]),
    );
    batchId = r.batchIds.single;
  });
  tearDown(() => db.close());

  test('a batch is not expired through its expiry day', () async {
    expect(await at(DateTime.utc(2027, 1, 10, 23)).expired(), isEmpty);
    final e = await at(DateTime.utc(2027, 1, 11, 1)).expired();
    expect(e.single.qty, 100);
    expect(e.single.cost, 700);
    expect(e.single.productName, 'Panadol');
  });

  test('write-off empties the batch at its cost and is audited', () async {
    final repo = at(DateTime.utc(2027, 2, 1));
    final total = await repo.writeOff([batchId]);
    expect(total, 700);
    expect(await db.batchStock(batchId), 0);
    final m = (await db.select(db.stockMovements).get())
        .singleWhere((x) => x.type == 'expiry_writeoff');
    expect(m.quantityBase, -100);
    expect(m.costAmount, -700);
    expect(await repo.expired(), isEmpty);
    expect((await db.select(db.auditLog).get()).map((a) => a.action),
        contains('stock.expiry_writeoff'));
  });

  test('partly sold batch writes off only what is left', () async {
    await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
        batchId: batchId,
        productId: (await db.select(db.batches).getSingle()).productId,
        type: 'sale',
        quantityBase: -40,
        costAmount: const Value(-280)));
    final total = await at(DateTime.utc(2027, 2, 1)).writeOff([batchId]);
    expect(total, 420);
    expect(await db.batchStock(batchId), 0);
  });

  test('a non-expired batch or empty list is refused, nothing written',
      () async {
    final repo = at(DateTime.utc(2026, 12, 20));
    await expectLater(
        repo.writeOff([batchId]), throwsA(isA<NotExpiredException>()));
    await expectLater(repo.writeOff([]), throwsArgumentError);
    expect(await db.batchStock(batchId), 100);
  });
}
