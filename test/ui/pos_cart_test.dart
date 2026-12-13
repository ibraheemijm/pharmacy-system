import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';

import 'test_helpers.dart';

Future<void> prepare(WidgetTester tester, AppDatabase db) async {
  await seedUser(tester, db);
  await tester.runAsync(() async {
    final repo = ProductRepository(db);
    final panadol = await repo.create(const ProductInput(
      name: 'Panadol',
      units: [
        UnitInput(name: 'حبة', factor: 1, salePrice: 10),
        UnitInput(name: 'شريط', factor: 10, salePrice: 90),
        UnitInput(name: 'علبة', factor: 100, salePrice: 800),
      ],
    ));
    await repo.create(const ProductInput(
      name: 'Amoxil',
      units: [UnitInput(name: 'علبة', factor: 1, salePrice: 1500)],
    ));
    final b = await db.into(db.batches).insertReturning(
          BatchesCompanion.insert(
            productId: panadol.id,
            batchNumber: 'B1',
            expiryDate: DateTime.utc(2099, 6, 1),
            costTotal: 625,
            qtyReceivedBase: 250,
          ),
        );
    await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
          batchId: b.id,
          productId: panadol.id,
          type: 'purchase',
          quantityBase: 250,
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

Future<void> addPanadol(WidgetTester tester) async {
  await enterKey(tester, 'pos_search_field', 'pana');
  await settle(tester);
  await tester.tap(find.text('Panadol'));
  await settle(tester);
}

String totalText(WidgetTester tester) =>
    (tester.widget<Text>(find.descendant(
      of: find.byKey(const Key('pos_total')),
      matching: find.byType(Text),
    ).last)).data!;

void main() {
  testWidgets('add, change unit, quantity, total and remove', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);

    await addPanadol(tester);
    expect(find.text('علبة'), findsOneWidget); // unit button
    expect(totalText(tester), '800');

    await tapKey(tester, 'cart_inc_0'); // 2 boxes = 200 <= 250
    expect(find.byKey(const Key('cart_qty_0')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('cart_qty_0'))).data, '2');
    expect(totalText(tester), '1,600');

    await tapKey(tester, 'cart_inc_0'); // 300 > 250: refused
    await tester.pump();
    expect(find.text('لا يوجد مخزون كافٍ'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('cart_qty_0'))).data, '2');

    await tapKey(tester, 'cart_unit_0'); // strip
    expect(totalText(tester), '180');
    await tapKey(tester, 'cart_unit_0'); // pill
    expect(totalText(tester), '20');

    await tapKey(tester, 'cart_remove_0');
    expect(find.text('السلة فارغة'), findsOneWidget);
    expect(totalText(tester), '0');

    await tester.runAsync(db.close);
  });

  testWidgets('out-of-stock product is not added', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);

    await enterKey(tester, 'pos_search_field', 'amoxil');
    await settle(tester);
    await tester.tap(find.text('Amoxil'));
    await settle(tester);
    expect(find.text('السلة فارغة'), findsOneWidget);
    expect(find.textContaining('غير متوفر في المخزون'), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('Tab in the search field and F3 switch the unit', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);
    await addPanadol(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab); // box -> strip
    await tester.pump();
    expect(totalText(tester), '90');

    await tester.sendKeyEvent(LogicalKeyboardKey.f3); // strip -> pill
    await tester.pump();
    expect(totalText(tester), '10');

    await tester.runAsync(db.close);
  });

  testWidgets('F1 opens the catalog and picking adds to the cart',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);

    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await settle(tester);
    expect(find.text('دليل الأصناف'), findsOneWidget);
    expect(find.text('Amoxil'), findsOneWidget); // whole catalog, even no stock

    await enterKey(tester, 'catalog_search_field', 'pana');
    await settle(tester);
    expect(find.text('Amoxil'), findsNothing);
    await tester.tap(find.text('Panadol'));
    await settle(tester);

    expect(find.text('دليل الأصناف'), findsNothing);
    expect(find.byKey(const Key('cart_row_0')), findsOneWidget);
    expect(totalText(tester), '800');

    await tester.runAsync(db.close);
  });
}
