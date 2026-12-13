import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

import 'test_helpers.dart';

Future<void> openProducts(WidgetTester tester, AppDatabase db) async {
  await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
  await pumpApp(tester, db);
  await loginAs(tester, 'homi', '4821');
  await tapKey(tester, 'nav_products');
}

String fieldText(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(Key(key))).controller!.text;

void main() {
  testWidgets('cashiers do not see the products tab', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    expect(find.byKey(const Key('nav_shift')), findsOneWidget);
    expect(find.byKey(const Key('nav_products')), findsNothing);
    await tester.runAsync(db.close);
  });

  testWidgets('owner adds a product with units and barcode, then edits it',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await openProducts(tester, db);
    expect(find.text('لا توجد أصناف مطابقة'), findsOneWidget);

    // add
    await tapKey(tester, 'add_product_button');
    await enterKey(tester, 'pf_name', 'Panadol');
    await enterKey(tester, 'pf_ingredient', 'Paracetamol');
    await tapKey(tester, 'pf_tpl_full');
    await enterKey(tester, 'pf_unit_price_0', '10');
    await enterKey(tester, 'pf_unit_price_1', '٩٠'); // Arabic digits
    await enterKey(tester, 'pf_unit_price_2', '800');
    await enterKey(tester, 'pf_barcodes', '6001234');
    await enterKey(tester, 'pf_min_stock', '50');
    await tapKey(tester, 'pf_save');

    expect(find.text('Panadol'), findsOneWidget);
    final repo = ProductRepository(db);
    final saved = (await tester.runAsync(() => repo.search('panadol')))!.single;
    expect(saved.units.map((u) => u.factorToBase), [100, 10, 1]);
    expect(saved.units.map((u) => u.salePrice), [800, 90, 10]);
    expect(saved.product.minStock, 50);

    // edit: rename, change a price, add a barcode
    await tapKey(tester, 'product_row_${saved.product.id}');
    expect(fieldText(tester, 'pf_name'), 'Panadol');
    expect(fieldText(tester, 'pf_unit_name_0'), 'حبة'); // base unit first
    await enterKey(tester, 'pf_name', 'Panadol Extra');
    await enterKey(tester, 'pf_unit_price_2', '850');
    await enterKey(tester, 'pf_barcodes', '6001234\n6005678');
    await tapKey(tester, 'pf_save');

    expect(find.text('Panadol Extra'), findsOneWidget);
    final details = (await tester
        .runAsync(() => repo.details(saved.product.id)))!;
    expect(details.product.name, 'Panadol Extra');
    expect(details.units.first.salePrice, 850);
    expect(details.barcodes, ['6001234', '6005678']);

    await tester.runAsync(db.close);
  });

  testWidgets('validation messages keep the dialog open', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await openProducts(tester, db);

    await tapKey(tester, 'add_product_button');
    await tapKey(tester, 'pf_save');
    expect(find.text('اسم الصنف مطلوب'), findsOneWidget);

    await enterKey(tester, 'pf_name', 'Aspirin');
    await tapKey(tester, 'pf_add_unit');
    await enterKey(tester, 'pf_unit_name_1', 'شريط');
    await enterKey(tester, 'pf_unit_factor_1', '1');
    await tapKey(tester, 'pf_save');
    expect(find.textContaining('يجب أن يكون رقماً أكبر من 1'), findsOneWidget);

    await enterKey(tester, 'pf_unit_factor_1', '10');
    await enterKey(tester, 'pf_unit_price_0', '1.5');
    await tapKey(tester, 'pf_save');
    expect(find.textContaining('غير صحيح'), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('a barcode of another product is rejected with a message',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await openProducts(tester, db);
    await tester.runAsync(() => ProductRepository(db).create(const ProductInput(
          name: 'Existing',
          units: [UnitInput(name: 'علبة', factor: 1)],
          barcodes: ['999'],
        )));

    await tapKey(tester, 'add_product_button');
    await enterKey(tester, 'pf_name', 'Newcomer');
    await enterKey(tester, 'pf_barcodes', '999');
    await tapKey(tester, 'pf_save');
    expect(find.textContaining('مستخدم لصنف آخر'), findsOneWidget);
    expect(find.byKey(const Key('pf_save')), findsOneWidget); // still open

    await tester.runAsync(db.close);
  });

  testWidgets('inactive products are listed and marked', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    await tester.runAsync(() => ProductRepository(db).create(const ProductInput(
          name: 'Old drug',
          isActive: false,
          units: [UnitInput(name: 'علبة', factor: 1)],
        )));
    await pumpApp(tester, db);
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_products');
    expect(find.text('Old drug'), findsOneWidget);
    expect(find.text('غير فعال'), findsOneWidget);
    await tester.runAsync(db.close);
  });
}
