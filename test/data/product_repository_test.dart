import 'package:drift/drift.dart' show Value;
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

  const ladder = [
    UnitInput(name: 'حبة', factor: 1, salePrice: 10),
    UnitInput(name: 'شريط', factor: 10, salePrice: 90),
    UnitInput(name: 'علبة', factor: 100, salePrice: 800),
  ];

  ProductInput input(
    String name, {
    String? trade,
    String? ingredient,
    List<String> barcodes = const [],
    bool active = true,
  }) =>
      ProductInput(
        name: name,
        tradeName: trade,
        activeIngredient: ingredient,
        barcodes: barcodes,
        isActive: active,
        units: ladder,
      );

  Future<void> addStock(
    Product p,
    DateTime expiry,
    int qty, {
    String batch = 'B',
    int sold = 0,
  }) async {
    final b = await db.into(db.batches).insertReturning(BatchesCompanion.insert(
          productId: p.id,
          batchNumber: batch,
          expiryDate: expiry,
          costTotal: qty * 5,
          qtyReceivedBase: qty,
        ));
    await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
        batchId: b.id, productId: p.id, type: 'purchase', quantityBase: qty));
    if (sold > 0) {
      await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
          batchId: b.id, productId: p.id, type: 'sale', quantityBase: -sold));
    }
  }

  Future<List<String>> names(String q, {bool allowEmpty = false}) async =>
      (await repo.search(q, today: today, allowEmpty: allowEmpty))
          .map((h) => h.product.name)
          .toList();

  group('create', () {
    test('stores product, units, barcodes and the search key', () async {
      final p = await repo.create(
        input('بنادول', trade: 'Panadol', ingredient: 'Paracetamol',
            barcodes: ['6001', '٦٠٠٢']),
      );
      expect(p.searchKey, 'بنادول panadol paracetamol');
      final units = await db.select(db.productUnits).get();
      expect(units.length, 3);
      expect(units.where((u) => u.isBase).single.factorToBase, 1);
      final codes = (await db.select(db.productBarcodes).get())
          .map((b) => b.barcode)
          .toSet();
      expect(codes, {'6001', '6002'}); // Arabic digits normalized
    });

    test('blank barcodes are ignored', () async {
      await repo.create(input('A', barcodes: ['', '  ']));
      expect(await db.select(db.productBarcodes).get(), isEmpty);
    });

    test('validation errors', () async {
      expect(() => repo.create(input('  ')), throwsArgumentError);
      expect(
        () => repo.create(const ProductInput(name: 'A', units: [])),
        throwsArgumentError,
      );
      expect(
        () => repo.create(const ProductInput(
            name: 'A', units: [UnitInput(name: 'علبة', factor: 10)])),
        throwsArgumentError, // no base unit with factor 1
      );
      expect(
        () => repo.create(const ProductInput(name: 'A', units: [
          UnitInput(name: 'حبة', factor: 1),
          UnitInput(name: 'شريط', factor: 1),
        ])),
        throwsArgumentError, // duplicate factor
      );
      expect(
        () => repo.create(const ProductInput(name: 'A', units: [
          UnitInput(name: 'حبة', factor: 1),
          UnitInput(name: 'حبة', factor: 10),
        ])),
        throwsArgumentError, // duplicate name
      );
      expect(
        () => repo.create(const ProductInput(
            name: 'A', units: [UnitInput(name: 'حبة', factor: 0)])),
        throwsArgumentError,
      );
      expect(
        () => repo.create(const ProductInput(
            name: 'A',
            units: [UnitInput(name: 'حبة', factor: 1, salePrice: -1)])),
        throwsArgumentError,
      );
      expect(
        () => repo.create(input('A', barcodes: ['1', '1'])),
        throwsArgumentError,
      );
      expect(await db.select(db.products).get(), isEmpty);
    });

    test('a barcode used by another product is rejected atomically', () async {
      await repo.create(input('A', barcodes: ['111']));
      await expectLater(
        repo.create(input('B', barcodes: ['222', '111'])),
        throwsA(isA<DuplicateBarcodeException>()),
      );
      // nothing of B was saved
      expect((await db.select(db.products).get()).map((p) => p.name), ['A']);
      expect((await db.select(db.productBarcodes).get()).length, 1);
    });

    test('a soft-deleted barcode is revived for the new product', () async {
      final a = await repo.create(input('A', barcodes: ['111']));
      await (db.update(db.productBarcodes)
            ..where((b) => b.productId.equals(a.id)))
          .write(ProductBarcodesCompanion(deletedAt: Value(DateTime.utc(2026))));
      final b = await repo.create(input('B', barcodes: ['111']));
      final rows = await db.select(db.productBarcodes).get();
      expect(rows.single.productId, b.id);
      expect(rows.single.deletedAt, isNull);
    });
  });

  group('search', () {
    test('matches name, trade name and active ingredient, any case', () async {
      await repo.create(
          input('بنادول', trade: 'Panadol', ingredient: 'Paracetamol'));
      await repo.create(input('Augmentin', ingredient: 'Amoxicillin'));
      expect(await names('PANA'), ['بنادول']);
      expect(await names('paracet'), ['بنادول']);
      expect(await names('amoxi'), ['Augmentin']);
      expect(await names('بنا'), ['بنادول']);
      expect(await names('xyz'), isEmpty);
    });

    test('Arabic spelling variants match', () async {
      await repo.create(input('أموكسيسيلين'));
      await repo.create(input('حبوب مسكّنة'));
      expect(await names('اموكسيسيلين'), ['أموكسيسيلين']);
      expect(await names('إموكس'), ['أموكسيسيلين']);
      expect(await names('مسكنه'), ['حبوب مسكّنة']);
    });

    test('every word must match, in any order', () async {
      await repo.create(input('Panadol Extra'));
      await repo.create(input('Panadol Cold'));
      expect(await names('panadol extra'), ['Panadol Extra']);
      expect(await names('extra panadol'), ['Panadol Extra']);
      expect((await names('panadol')).length, 2);
    });

    test('names starting with the query come first', () async {
      await repo.create(input('Pro Vitamin'));
      await repo.create(input('Vitamin C'));
      expect(await names('vitamin'), ['Vitamin C', 'Pro Vitamin']);
    });

    test('exact barcode first, Arabic digits accepted', () async {
      final a = await repo.create(input('Test 123'));
      final b = await repo.create(input('Other', barcodes: ['123']));
      for (final q in ['123', '١٢٣']) {
        final hits = await repo.search(q, today: today);
        expect(hits.map((h) => h.product.id), [b.id, a.id]);
        expect(hits.first.exactBarcode, isTrue);
        expect(hits.last.exactBarcode, isFalse);
      }
    });

    test('empty query, wildcards and limits', () async {
      for (final n in ['A', 'B', 'C', 'D', 'E']) {
        await repo.create(input(n));
      }
      expect(await names(''), isEmpty);
      expect(await names('   '), isEmpty);
      expect(await names('%'), isEmpty);
      expect(await names('_'), isEmpty);
      expect(await names('', allowEmpty: true), ['A', 'B', 'C', 'D', 'E']);
      expect(
        (await repo.search('', allowEmpty: true, limit: 3, today: today))
            .length,
        3,
      );
    });

    test('inactive and soft-deleted products', () async {
      await repo.create(input('Active one'));
      await repo.create(input('Inactive one', active: false));
      final gone = await repo.create(input('Deleted one'));
      await (db.update(db.products)..where((p) => p.id.equals(gone.id)))
          .write(ProductsCompanion(deletedAt: Value(DateTime.utc(2026))));

      expect(await names('one'), ['Active one']);
      final all = await repo.search('one', includeInactive: true, today: today);
      expect(all.map((h) => h.product.name).toSet(),
          {'Active one', 'Inactive one'});
    });

    test('units come back biggest first', () async {
      await repo.create(input('A'));
      final hit = (await repo.search('A', today: today)).single;
      expect(hit.units.map((u) => u.factorToBase), [100, 10, 1]);
      expect(hit.ladder.first.name, 'علبة');
    });
  });

  group('stock in results', () {
    test('sums sellable batches, ignores expired and empty ones', () async {
      final p = await repo.create(input('Panadol'));
      await addStock(p, DateTime.utc(2026, 12, 12), 50, batch: 'expired');
      await addStock(p, DateTime.utc(2027, 1, 1), 30, batch: 'b2', sold: 5);
      await addStock(p, DateTime.utc(2028, 1, 1), 20, batch: 'b3');
      await addStock(p, DateTime.utc(2026, 12, 20), 10, batch: 'gone', sold: 10);

      final hit = (await repo.search('panadol', today: today)).single;
      expect(hit.sellableStockBase, 45); // 25 + 20
      expect(hit.nearestExpiry, DateTime.utc(2027, 1, 1));
    });

    test('a batch is sellable through its expiry day', () async {
      final p = await repo.create(input('A'));
      await addStock(p, DateTime.utc(2026, 12, 13), 7);
      final hit = (await repo.search('A', today: today)).single;
      expect(hit.sellableStockBase, 7);
      expect(hit.nearestExpiry, DateTime.utc(2026, 12, 13));
    });

    test('no stock means zero and no expiry', () async {
      await repo.create(input('A'));
      final hit = (await repo.search('A', today: today)).single;
      expect(hit.sellableStockBase, 0);
      expect(hit.nearestExpiry, isNull);
    });
  });
}
