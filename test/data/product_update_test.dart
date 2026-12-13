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

  Future<Product> make({List<String> barcodes = const ['111']}) =>
      repo.create(ProductInput(
        name: 'Panadol',
        activeIngredient: 'Paracetamol',
        barcodes: barcodes,
        units: const [
          UnitInput(name: 'حبة', factor: 1, salePrice: 10),
          UnitInput(name: 'شريط', factor: 10, salePrice: 90),
          UnitInput(name: 'علبة', factor: 100, salePrice: 800),
        ],
      ));

  /// The current form state of [id], as an editable input.
  Future<ProductInput> reload(String id, {String? name}) async {
    final d = (await repo.details(id))!;
    return ProductInput(
      name: name ?? d.product.name,
      activeIngredient: d.product.activeIngredient,
      barcodes: d.barcodes,
      units: [
        for (final u in d.units)
          UnitInput(
              id: u.id,
              name: u.name,
              factor: u.factorToBase,
              salePrice: u.salePrice),
      ],
    );
  }

  test('details returns units biggest first and active barcodes', () async {
    final p = await make(barcodes: ['111', '222']);
    final d = (await repo.details(p.id))!;
    expect(d.product.name, 'Panadol');
    expect(d.units.map((u) => u.factorToBase), [100, 10, 1]);
    expect(d.barcodes, ['111', '222']);
    expect(await repo.details('nope'), isNull);
  });

  test('update changes fields and the search key', () async {
    final p = await make();
    final input = await reload(p.id, name: 'Panadol Extra');
    final updated = await repo.update(p.id, input);
    expect(updated.name, 'Panadol Extra');
    expect(updated.searchKey, 'panadol extra paracetamol');
    expect(await repo.search('extra', today: today), hasLength(1));
    expect(await repo.search('panadol', today: today), hasLength(1));
  });

  test('update: edit a unit by id, add a unit, remove a unit', () async {
    final p = await make();
    final d = (await repo.details(p.id))!;
    final box = d.units.first; // علبة 100
    final strip = d.units[1]; // شريط 10
    final pill = d.units.last; // حبة 1
    await repo.update(
      p.id,
      ProductInput(name: 'Panadol', units: [
        UnitInput(id: pill.id, name: 'حبة', factor: 1, salePrice: 12),
        UnitInput(id: box.id, name: 'علبة', factor: 120, salePrice: 900),
        const UnitInput(name: 'كرتونة', factor: 1200, salePrice: 8000),
        // the strip is removed
      ]),
    );
    final after = (await repo.details(p.id))!;
    expect(after.units.map((u) => u.name), ['كرتونة', 'علبة', 'حبة']);
    expect(after.units.firstWhere((u) => u.id == box.id).factorToBase, 120);
    expect(after.units.firstWhere((u) => u.id == pill.id).salePrice, 12);
    // soft delete, not a physical delete
    final removed = await (db.select(db.productUnits)
          ..where((u) => u.id.equals(strip.id)))
        .getSingle();
    expect(removed.deletedAt, isNotNull);
  });

  test('update: barcodes removed, kept and added', () async {
    final p = await make(barcodes: ['111', '222']);
    final input = await reload(p.id);
    await repo.update(
      p.id,
      ProductInput(name: input.name, units: input.units, barcodes: ['222', '333']),
    );
    expect((await repo.details(p.id))!.barcodes, ['222', '333']);
    // the removed barcode is soft-deleted and no longer finds the product
    expect(await repo.search('111', today: today), isEmpty);
    // ...and can be revived on another product
    final other = await repo.create(const ProductInput(
        name: 'Other',
        units: [UnitInput(name: 'علبة', factor: 1)],
        barcodes: ['111']));
    expect((await repo.details(other.id))!.barcodes, ['111']);
  });

  test('update with a barcode of another product fails and changes nothing',
      () async {
    final a = await make(barcodes: ['111']);
    final b = await repo.create(const ProductInput(
        name: 'B', units: [UnitInput(name: 'علبة', factor: 1)], barcodes: ['222']));
    final input = await reload(b.id, name: 'B renamed');
    await expectLater(
      repo.update(
        b.id,
        ProductInput(name: input.name, units: input.units, barcodes: ['111']),
      ),
      throwsA(isA<DuplicateBarcodeException>()),
    );
    expect((await repo.details(b.id))!.product.name, 'B');
    expect((await repo.details(b.id))!.barcodes, ['222']);
    expect((await repo.details(a.id))!.barcodes, ['111']);
  });

  test('deactivating hides the product from the default search', () async {
    final p = await make();
    final d = await reload(p.id);
    await repo.update(
      p.id,
      ProductInput(name: d.name, units: d.units, isActive: false),
    );
    expect(await repo.search('panadol', today: today), isEmpty);
    expect(
      await repo.search('panadol', today: today, includeInactive: true),
      hasLength(1),
    );
  });

  test('update validates, and unknown products fail', () async {
    final p = await make();
    expect(
      () => repo.update(
          p.id, const ProductInput(name: '', units: [UnitInput(name: 'a', factor: 1)])),
      throwsArgumentError,
    );
    await expectLater(
      repo.update('missing',
          const ProductInput(name: 'x', units: [UnitInput(name: 'a', factor: 1)])),
      throwsStateError,
    );
  });

  test('update writes an audit entry and bumps updated_at', () async {
    final p = await make();
    final later = DateTime.utc(2026, 12, 14);
    final r2 = ProductRepository(db, clock: () => later);
    final input = await reload(p.id, name: 'Renamed');
    final updated = await r2.update(p.id, input);
    expect(updated.updatedAt.toUtc(), later);
    final actions =
        (await db.select(db.auditLog).get()).map((a) => a.action).toList();
    expect(actions, containsAll(['product.create', 'product.update']));
  });

  test('soft-deleted product cannot be updated', () async {
    final p = await make();
    await (db.update(db.products)..where((x) => x.id.equals(p.id)))
        .write(ProductsCompanion(deletedAt: Value(DateTime.utc(2026))));
    await expectLater(
      repo.update(p.id,
          const ProductInput(name: 'x', units: [UnitInput(name: 'a', factor: 1)])),
      throwsStateError,
    );
  });
}
