import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';

import 'package:pharmacy_system/ui/pos/product_hit_tile.dart';

import 'test_helpers.dart';

Future<void> prepare(WidgetTester tester, AppDatabase db) async {
  await seedUser(tester, db);
  await tester.runAsync(() async {
    final repo = ProductRepository(db);
    final panadol = await repo.create(const ProductInput(
      name: 'Panadol',
      activeIngredient: 'Paracetamol',
      units: [
        UnitInput(name: 'حبة', factor: 1, salePrice: 10),
        UnitInput(name: 'شريط', factor: 10, salePrice: 90),
        UnitInput(name: 'علبة', factor: 100, salePrice: 800),
      ],
      barcodes: ['6001234'],
    ));
    await repo.create(const ProductInput(
      name: 'أموكسيسيلين 500',
      units: [UnitInput(name: 'علبة', factor: 1, salePrice: 1500)],
    ));
    final batch = await db.into(db.batches).insertReturning(
          BatchesCompanion.insert(
            productId: panadol.id,
            batchNumber: 'B1',
            expiryDate: DateTime.utc(2099, 6, 1),
            costTotal: 625,
            qtyReceivedBase: 125,
          ),
        );
    await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
          batchId: batch.id,
          productId: panadol.id,
          type: 'purchase',
          quantityBase: 125,
        ));
  });
  await pumpApp(tester, db);
  await loginAs(tester, 'sara', '1357');
  await tapKey(tester, 'nav_shift');
  await tapKey(tester, 'open_shift_button');
  await enterKey(tester, 'opening_cash_field', '0');
  await tapKey(tester, 'confirm_open_button');
  await tapKey(tester, 'nav_pos');
}

void main() {
  testWidgets('typing shows matches with stock ladder and expiry',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);

    await enterKey(tester, 'pos_search_field', 'pana');
    await settle(tester);
    expect(find.text('Panadol'), findsOneWidget);
    expect(find.textContaining('1 علبة + 2 شريط + 5 حبة'), findsOneWidget);
    expect(find.textContaining('06/2099'), findsOneWidget);
    expect(find.text('غير متوفر'), findsNothing);

    await tester.runAsync(db.close);
  });

  testWidgets('Arabic spelling is forgiving; no stock shows unavailable',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);

    await enterKey(tester, 'pos_search_field', 'اموكسيسيلين');
    await settle(tester);
    expect(find.text('أموكسيسيلين 500'), findsOneWidget);
    expect(find.text('غير متوفر'), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('tapping a result picks it and clears the search',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);
    expect(find.text('السلة فارغة'), findsOneWidget);

    await enterKey(tester, 'pos_search_field', 'pana');
    await settle(tester);
    await tester.tap(find.text('Panadol'));
    await settle(tester);

    expect(find.byKey(const Key('cart_row_0')), findsOneWidget);
    expect(find.text('السلة فارغة'), findsNothing);
    final field =
        tester.widget<TextField>(find.byKey(const Key('pos_search_field')));
    expect(field.controller!.text, isEmpty);
    expect(find.byType(ProductHitTile), findsNothing); // results closed

    await tester.runAsync(db.close);
  });

  testWidgets('a scanned barcode (Arabic digits) + Enter picks the product',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);

    await enterKey(tester, 'pos_search_field', '٦٠٠١٢٣٤');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);

    expect(find.byKey(const Key('cart_row_0')), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('no match shows a message', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);

    await enterKey(tester, 'pos_search_field', 'zzzz');
    await settle(tester);
    expect(find.text('لا توجد نتائج مطابقة'), findsOneWidget);

    await tester.runAsync(db.close);
  });
}
