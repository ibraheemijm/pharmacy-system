import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/customer_repository.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';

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
    ));
    await repo.create(const ProductInput(
      name: 'Adol',
      activeIngredient: 'Paracetamol',
      units: [UnitInput(name: 'علبة', factor: 1, salePrice: 300)],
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

  testWidgets('F2 shows alternatives of the typed product and adds one',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);
    // give Adol stock so it can be added
    await tester.runAsync(() async {
      final adol = (await ProductRepository(db).search('adol'))
          .firstWhere((h) => h.product.name == 'Adol');
      final b = await db.into(db.batches).insertReturning(
            BatchesCompanion.insert(
              productId: adol.product.id,
              batchNumber: 'A1',
              expiryDate: DateTime.utc(2099, 1, 1),
              costTotal: 1,
              qtyReceivedBase: 5,
            ),
          );
      await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
            batchId: b.id,
            productId: adol.product.id,
            type: 'purchase',
            quantityBase: 5,
          ));
    });

    await enterKey(tester, 'pos_search_field', 'panadol');
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await settle(tester);
    expect(find.text('بدائل «Panadol»'), findsOneWidget);
    expect(find.text('Amoxil'), findsNothing);
    await tester.tap(find.text('Adol'));
    await settle(tester);

    expect(find.text('بدائل «Panadol»'), findsNothing);
    expect(find.byKey(const Key('cart_row_0')), findsOneWidget);
    expect(totalText(tester), '300');

    await tester.runAsync(db.close);
  });

  testWidgets('F2 with nothing selected explains what to do', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await settle(tester);
    expect(find.textContaining('اختر صنفاً'), findsOneWidget);
    await tester.runAsync(db.close);
  });

  testWidgets('F2 on a product without alternatives says so', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);
    await enterKey(tester, 'pos_search_field', 'amoxil');
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await settle(tester);
    expect(find.textContaining('لا توجد بدائل'), findsOneWidget);
    await tester.runAsync(db.close);
  });

  testWidgets('F4 holds the cart, then resumes it from the list',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);
    await addPanadol(tester);
    await tapKey(tester, 'cart_unit_0'); // strip
    expect(totalText(tester), '90');

    await tester.sendKeyEvent(LogicalKeyboardKey.f4);
    await settle(tester);
    expect(find.text('السلة فارغة'), findsOneWidget);
    expect(find.text('عُلّقت الفاتورة'), findsOneWidget);
    expect(totalText(tester), '0');

    await tester.sendKeyEvent(LogicalKeyboardKey.f4); // empty cart: list
    await settle(tester);
    expect(find.text('الفواتير المعلّقة'), findsOneWidget);
    await tapKey(tester, 'held_row_0');

    expect(find.byKey(const Key('cart_row_0')), findsOneWidget);
    expect(find.text('شريط'), findsOneWidget); // same unit as when held
    expect(totalText(tester), '90');

    // nothing left on hold
    await tester.sendKeyEvent(LogicalKeyboardKey.f4); // holds again...
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.f4);
    await settle(tester);
    await tapKey(tester, 'held_discard_0');
    expect(find.text('لا توجد فواتير معلّقة'), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('F4 with nothing held says so', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);
    await tester.sendKeyEvent(LogicalKeyboardKey.f4);
    await settle(tester);
    expect(find.text('لا توجد فواتير معلّقة'), findsOneWidget);
    await tester.runAsync(db.close);
  });

  testWidgets('F8 dialog: exact cash, then credit needs a customer',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);
    await tester.runAsync(() => CustomerRepository(db)
        .create(name: 'أحمد', creditLimit: 5000));
    await addPanadol(tester); // 1 box = 800

    await tester.sendKeyEvent(LogicalKeyboardKey.f8);
    await settle(tester);
    expect(find.text('الدفع'), findsOneWidget);
    expect(find.text('آجل: 0'), findsOneWidget);
    expect(find.byKey(const Key('pay_discount')), findsNothing); // cashier

    await enterKey(tester, 'pay_cash', '1000');
    expect(find.text('الباقي للزبون: 200'), findsOneWidget);

    await enterKey(tester, 'pay_cash', '300');
    expect(find.textContaining('اختر عميلاً'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('pay_confirm'))).onPressed,
        isNull);

    await enterKey(tester, 'pay_customer_search', 'احمد');
    await settle(tester);
    final row = find.textContaining('عليه: 0');
    await tester.tap(row.first);
    await settle(tester);
    expect(find.text('آجل: 500'), findsOneWidget);
    await tapKey(tester, 'pay_confirm');
    expect(find.text('الدفع'), findsNothing);
    expect(find.textContaining('تم البيع INV-000001'), findsOneWidget);
    final inv = (await tester.runAsync(() => db.select(db.invoices).getSingle()))!;
    expect([inv.total, inv.paidTotal, inv.dueAmount], [800, 300, 500]);
    expect(find.text('السلة فارغة'), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('F12 quick cash on an empty cart explains', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await settle(tester);
    expect(find.text('السلة فارغة'), findsWidgets);
    await tester.runAsync(db.close);
  });

  testWidgets('F12 pays the whole cart in cash without a dialog',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await prepare(tester, db);
    await addPanadol(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await settle(tester);
    expect(find.text('الدفع'), findsNothing);
    expect(find.textContaining('تم البيع INV-000001'), findsOneWidget);
    expect(find.text('السلة فارغة'), findsOneWidget);
    expect(await tester.runAsync(() => db.select(db.invoices).get()), hasLength(1));
    await tester.runAsync(db.close);
  });
}
