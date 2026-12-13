import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/data/repositories/purchase_repository.dart';

void main() {
  late AppDatabase db;
  late PurchaseRepository repo;
  late ProductRepository products;
  late Product panadol;
  late List<ProductUnit> units; // biggest first
  final now = DateTime.utc(2026, 12, 13, 9);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = PurchaseRepository(db, clock: () => now);
    products = ProductRepository(db, clock: () => now);
    panadol = await products.create(const ProductInput(
      name: 'Panadol',
      units: [
        UnitInput(name: 'حبة', factor: 1),
        UnitInput(name: 'شريط', factor: 10),
        UnitInput(name: 'علبة', factor: 100),
      ],
    ));
    units = (await products.details(panadol.id))!.units;
  });
  tearDown(() => db.close());

  PurchaseLineInput line({
    int qty = 2,
    int unit = 0,
    String batch = 'B1',
    DateTime? expiry,
    int cost = 1000,
  }) =>
      PurchaseLineInput(
        productId: panadol.id,
        unitId: units[unit].id,
        quantity: qty,
        batchNumber: batch,
        expiryDate: expiry ?? DateTime.utc(2028, 1, 31),
        lineCost: cost,
      );

  test('receives goods: batch, movement, ledger, all consistent', () async {
    final r = await repo.receive(
      PurchaseInput(
        supplierName: 'شركة النيل',
        invoiceNumber: 'INV-7',
        paidAmount: 400,
        lines: [line(qty: 2, cost: 1000)], // 2 boxes = 200 pills
      ),
      userId: null,
    );
    expect(r.purchase.totalCost, 1000);
    expect(r.purchase.paidAmount, 400);

    final batch = await (db.select(db.batches)
          ..where((b) => b.id.equals(r.batchIds.single)))
        .getSingle();
    expect(batch.qtyReceivedBase, 200);
    expect(batch.costTotal, 1000);
    expect(batch.expiryDate.toUtc(), DateTime.utc(2028, 1, 31));
    expect(await db.batchStock(batch.id), 200);
    expect(await db.productStock(panadol.id), 200);

    final supplier = await db.select(db.suppliers).getSingle();
    expect(supplier.name, 'شركة النيل');
    expect(await db.supplierBalance(supplier.id), 600); // 1000 - 400

    final moves = await db.select(db.stockMovements).get();
    expect(moves.single.type, 'purchase');
    expect(moves.single.costAmount, 1000);
    expect(moves.single.refId, r.purchase.id);
    expect(await db.select(db.purchaseItems).get(), hasLength(1));
    final actions =
        (await db.select(db.auditLog).get()).map((a) => a.action);
    expect(actions, contains('purchase.receive'));
  });

  test('unit conversion: strips and pills', () async {
    await repo.receive(PurchaseInput(supplierName: 'S', lines: [
      line(qty: 3, unit: 1, batch: 'A', cost: 300), // 3 strips = 30
      line(qty: 5, unit: 2, batch: 'B', cost: 0), // units[2] is the pill
    ]));
    // 3 strips (30) + 5 pills
    expect(await db.productStock(panadol.id), 30 + 5);
  });

  test('fully paid and fully credit purchases', () async {
    await repo.receive(PurchaseInput(
        supplierName: 'Paid', paidAmount: 1000, lines: [line()]));
    await repo.receive(PurchaseInput(supplierName: 'Credit', lines: [line()]));
    final byName = {
      for (final s in await db.select(db.suppliers).get()) s.name: s.id
    };
    expect(await db.supplierBalance(byName['Paid']!), 0);
    expect(await db.supplierBalance(byName['Credit']!), 1000);
  });

  test('same supplier name reuses the supplier', () async {
    await repo.receive(PurchaseInput(supplierName: ' Nile ', lines: [line()]));
    await repo.receive(PurchaseInput(supplierName: 'Nile', lines: [line(batch: 'B2')]));
    expect(await db.select(db.suppliers).get(), hasLength(1));
    expect(await db.select(db.batches).get(), hasLength(2));
  });

  test('a bad line rolls everything back', () async {
    await expectLater(
      repo.receive(PurchaseInput(supplierName: 'Ghost', lines: [
        line(batch: 'OK'),
        line(batch: 'EXPIRED', expiry: DateTime.utc(2026, 12, 12)),
      ])),
      throwsArgumentError,
    );
    expect(await db.select(db.purchases).get(), isEmpty);
    expect(await db.select(db.batches).get(), isEmpty);
    expect(await db.select(db.stockMovements).get(), isEmpty);
    expect(await db.select(db.suppliers).get(), isEmpty); // not even the supplier
  });

  test('expiring today is accepted', () async {
    await repo.receive(PurchaseInput(
        supplierName: 'S', lines: [line(expiry: DateTime.utc(2026, 12, 13))]));
    expect(await db.productStock(panadol.id), 200);
  });

  test('validation', () {
    ArgumentError? err(PurchaseInput i) {
      try {
        repo.receive(i);
      } on ArgumentError catch (e) {
        return e;
      }
      return null;
    }

    expect(err(const PurchaseInput(supplierName: 'S', lines: [])), isNotNull);
    expect(err(PurchaseInput(lines: [line()])), isNotNull); // no supplier
    expect(err(PurchaseInput(supplierName: 'S', lines: [line(qty: 0)])), isNotNull);
    expect(err(PurchaseInput(supplierName: 'S', lines: [line(cost: -1)])), isNotNull);
    expect(err(PurchaseInput(supplierName: 'S', lines: [line(batch: ' ')])), isNotNull);
    expect(
        err(PurchaseInput(supplierName: 'S', paidAmount: 5000, lines: [line()])),
        isNotNull);
    expect(
        err(PurchaseInput(supplierName: 'S', paidAmount: -1, lines: [line()])),
        isNotNull);
  });

  test('unit of another product / unknown product is rejected', () async {
    final other = await products.create(const ProductInput(
        name: 'Other', units: [UnitInput(name: 'علبة', factor: 1)]));
    await expectLater(
      repo.receive(PurchaseInput(supplierName: 'S', lines: [
        PurchaseLineInput(
          productId: other.id,
          unitId: units[0].id, // belongs to Panadol
          quantity: 1,
          batchNumber: 'X',
          expiryDate: DateTime.utc(2028, 1, 1),
          lineCost: 10,
        ),
      ])),
      throwsArgumentError,
    );
    expect(await db.select(db.purchases).get(), isEmpty);
  });

  test('received stock shows in the product search', () async {
    await repo.receive(PurchaseInput(supplierName: 'S', lines: [line(qty: 1)]));
    final hit = (await products.search('panadol', today: DateTime.utc(2026, 12, 13))).single;
    expect(hit.sellableStockBase, 100);
    expect(hit.nearestExpiry, DateTime.utc(2028, 1, 31));
  });
}
