import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/data/repositories/purchase_repository.dart';
import 'package:pharmacy_system/data/repositories/stock_count_repository.dart';

void main() {
  late AppDatabase db;
  late StockCountRepository repo;
  late String batchId;
  late String productId;
  final now = DateTime.utc(2026, 12, 15, 9);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = StockCountRepository(db, clock: () => now);
    final products = ProductRepository(db, clock: () => now);
    final p = await products.create(const ProductInput(
      name: 'Panadol',
      units: [UnitInput(name: 'حبة', factor: 1), UnitInput(name: 'علبة', factor: 100)],
    ));
    productId = p.id;
    final units = (await products.details(p.id))!.units; // biggest first
    final res = await PurchaseRepository(db, clock: () => now).receive(
      PurchaseInput(supplierName: 'S', lines: [
        PurchaseLineInput(
          productId: p.id,
          unitId: units[0].id,
          quantity: 2,
          batchNumber: 'B1',
          expiryDate: DateTime.utc(2027, 12, 1),
          lineCost: 1000,
        ),
      ]),
    );
    batchId = res.batchIds.single; // 200 base units, cost 1000
  });
  tearDown(() => db.close());

  Future<int> stock() async => db.batchStock(batchId);
  Future<List<StockMovement>> countMoves() => (db.select(db.stockMovements)
        ..where((m) => m.type.equals('count')))
      .get();

  test('start snapshots every batch with stock; only one open count', () async {
    final c = await repo.start();
    final lines = await repo.lines(c.id);
    expect(lines.single.expected, 200);
    expect(lines.single.counted, isNull);
    expect(lines.single.productName, 'Panadol');
    await expectLater(repo.start(), throwsA(isA<OpenCountExistsException>()));
  });

  test('nothing to count throws', () async {
    await expectLater(
        repo.start(productIds: ['nope']), throwsA(isA<ArgumentError>()));
  });

  test('shortage is written as a negative count movement at cost', () async {
    final c = await repo.start();
    final item = (await repo.lines(c.id)).single;
    await repo.setCounted(item.itemId, 190);
    final line = (await repo.lines(c.id)).single;
    expect(line.diff, -10);
    expect(line.diffValue, -50);

    final s = await repo.approve(c.id, userId: 'u1');
    expect(s.shortageValue, 50);
    expect(s.surplusValue, 0);
    final m = (await countMoves()).single;
    expect(m.quantityBase, -10);
    expect(m.costAmount, -50);
    expect(m.refType, 'stock_count');
    expect(m.refId, c.id);
    expect(await stock(), 190);
    expect(await repo.openCount(), isNull);
    final audit = await db.select(db.auditLog).get();
    expect(audit.map((a) => a.action), contains('stock.count.approve'));
  });

  test('surplus is a positive movement', () async {
    final c = await repo.start();
    final item = (await repo.lines(c.id)).single;
    await repo.setCounted(item.itemId, 210);
    final s = await repo.approve(c.id);
    expect(s.surplusValue, 50);
    expect((await countMoves()).single.quantityBase, 10);
    expect(await stock(), 210);
  });

  test('matching and uncounted rows write nothing', () async {
    final c = await repo.start();
    final item = (await repo.lines(c.id)).single;
    await repo.setCounted(item.itemId, 200);
    await repo.approve(c.id);
    expect(await countMoves(), isEmpty);
    expect(await stock(), 200);

    final c2 = await repo.start();
    final s = await repo.approve(c2.id);
    expect(s.uncounted, 1);
    expect(await countMoves(), isEmpty);
  });

  test('sales made after the snapshot are preserved', () async {
    final c = await repo.start();
    final item = (await repo.lines(c.id)).single;
    await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
        batchId: batchId,
        productId: productId,
        type: 'sale',
        quantityBase: -150,
        costAmount: const Value(-750)));
    await repo.setCounted(item.itemId, 190); // 10 missing vs snapshot
    await repo.approve(c.id);
    expect(await stock(), 40); // 200 - 150 - 10
  });

  test('a shortage larger than current stock is refused, nothing written',
      () async {
    final c = await repo.start();
    final item = (await repo.lines(c.id)).single;
    await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
        batchId: batchId,
        productId: productId,
        type: 'sale',
        quantityBase: -195,
        costAmount: const Value(-975)));
    await repo.setCounted(item.itemId, 190);
    await expectLater(
        repo.approve(c.id), throwsA(isA<CountNegativeStockException>()));
    expect(await countMoves(), isEmpty);
    expect((await repo.openCount())?.id, c.id);
  });

  test('validation and closed counts', () async {
    final c = await repo.start();
    final item = (await repo.lines(c.id)).single;
    await expectLater(repo.setCounted(item.itemId, -1), throwsArgumentError);
    await repo.cancel(c.id);
    expect(await repo.openCount(), isNull);
    await expectLater(
        repo.setCounted(item.itemId, 5), throwsA(isA<CountNotOpenException>()));
    await expectLater(repo.approve(c.id), throwsA(isA<CountNotOpenException>()));
  });
}
