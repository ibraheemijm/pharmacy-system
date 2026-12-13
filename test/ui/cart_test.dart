import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/ui/pos/cart.dart';

void main() {
  late AppDatabase db;
  late ProductRepository repo;
  late ProviderContainer c;
  final today = DateTime.utc(2026, 12, 13);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = ProductRepository(db, clock: () => today);
    c = ProviderContainer();
  });
  tearDown(() async {
    c.dispose();
    await db.close();
  });

  Future<ProductHit> make(
    String name,
    int stock, {
    List<UnitInput>? units,
  }) async {
    final p = await repo.create(ProductInput(
      name: name,
      units: units ??
          const [
            UnitInput(name: 'حبة', factor: 1, salePrice: 10),
            UnitInput(name: 'شريط', factor: 10, salePrice: 90),
            UnitInput(name: 'علبة', factor: 100, salePrice: 800),
          ],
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
    return (await repo.search(name, today: today)).single;
  }

  CartNotifier cart() => c.read(cartProvider.notifier);
  CartState state() => c.read(cartProvider);

  test('first add uses the biggest unit that fits the stock', () async {
    cart().add(await make('Big', 125));
    expect(state().lines.single.unit.name, 'علبة');
    expect(state().total, 800);

    cart().add(await make('Small', 50));
    expect(state().lines[1].unit.name, 'شريط');
    expect(state().lines[1].quantity, 1);

    cart().add(await make('Tiny', 3));
    expect(state().lines[2].unit.name, 'حبة');
  });

  test('out of stock products are refused', () async {
    expect(cart().add(await make('None', 0)), CartResult.outOfStock);
    expect(state().isEmpty, isTrue);
  });

  test('adding the same product again raises the quantity up to stock',
      () async {
    final hit = await make('P', 250);
    cart().add(hit);
    expect(cart().add(hit), CartResult.ok);
    expect(state().lines, hasLength(1));
    expect(state().lines.single.quantity, 2);
    expect(cart().add(hit), CartResult.stockLimit); // 300 > 250
    expect(state().lines.single.quantity, 2);
  });

  test('cycling units clamps the quantity to stock', () async {
    final hit = await make('P', 125);
    cart().add(hit); // 1 box
    cart().cycleUnit(); // strip
    expect(state().lines.single.unit.name, 'شريط');
    expect(cart().setQuantity(0, 12), CartResult.ok); // 120 base
    expect(cart().setQuantity(0, 13), CartResult.stockLimit);
    expect(state().lines.single.quantity, 12);

    cart().cycleUnit(); // pill: 12 strips = 120 base -> 120 pills fits
    expect(state().lines.single.unit.name, 'حبة');
    expect(state().lines.single.quantity, 12);

    expect(cart().setQuantity(0, 500), CartResult.stockLimit);
    expect(state().lines.single.quantity, 125);

    expect(cart().cycleUnit(), CartResult.stockLimit); // box: only 1 fits...
    expect(state().lines.single.unit.name, 'علبة');
    expect(state().lines.single.quantity, 1);
  });

  test('decrement to zero removes the line; remove keeps selection valid',
      () async {
    cart().add(await make('A', 100));
    cart().add(await make('B', 100));
    expect(state().selected, 1);
    cart().decrement(1);
    expect(state().lines, hasLength(1));
    expect(state().selected, 0);
    cart().remove(0);
    expect(state().isEmpty, isTrue);
    expect(state().selected, -1);
    expect(state().total, 0);
  });

  test('a unit without a price is flagged', () async {
    final hit = await make('NoPrice', 10, units: const [
      UnitInput(name: 'علبة', factor: 1),
    ]);
    cart().add(hit);
    expect(state().hasUnpriced, isTrue);
    expect(state().total, 0);
  });

  test('clear empties the cart', () async {
    cart().add(await make('A', 100));
    cart().clear();
    expect(state().isEmpty, isTrue);
  });
}
