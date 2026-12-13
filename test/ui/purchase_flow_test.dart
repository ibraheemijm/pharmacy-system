import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('cashiers do not see the purchases tab', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    expect(find.byKey(const Key('nav_purchases')), findsNothing);
    await tester.runAsync(db.close);
  });

  testWidgets('owner receives goods and stock shows up', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    final product = (await tester.runAsync(() => ProductRepository(db).create(
          const ProductInput(
            name: 'Panadol',
            units: [
              UnitInput(name: 'حبة', factor: 1),
              UnitInput(name: 'علبة', factor: 100),
            ],
          ),
        )))!;
    await pumpApp(tester, db);
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_purchases');

    // validation first
    await tapKey(tester, 'pu_save');
    expect(find.text('اسم المورد مطلوب'), findsOneWidget);
    await enterKey(tester, 'pu_supplier', 'شركة النيل');
    await tapKey(tester, 'pu_save');
    expect(find.text('أضف صنفاً واحداً على الأقل'), findsOneWidget);

    // add a line by searching
    await enterKey(tester, 'pu_product_search', 'panad');
    await settle(tester);
    await tapKey(tester, 'pu_hit_${product.id}');
    expect(find.byKey(const Key('pu_line_0')), findsOneWidget);

    await enterKey(tester, 'pu_qty_0', '3'); // 3 boxes (default = biggest unit)
    await enterKey(tester, 'pu_batch_0', 'B-77');
    await enterKey(tester, 'pu_expiry_0', '13/2027');
    await enterKey(tester, 'pu_cost_0', '3000');
    await tapKey(tester, 'pu_save');
    expect(find.textContaining('صلاحية «Panadol» غير صحيحة'), findsOneWidget);

    await enterKey(tester, 'pu_expiry_0', '٠٦/٢٠٢٩'); // Arabic digits
    await enterKey(tester, 'pu_paid', '5000');
    await tapKey(tester, 'pu_save');
    expect(find.text('المدفوع أكبر من إجمالي الفاتورة'), findsOneWidget);

    await enterKey(tester, 'pu_paid', '1000');
    await tapKey(tester, 'pu_save');
    expect(find.byKey(const Key('pu_success')), findsOneWidget);
    expect(find.byKey(const Key('pu_line_0')), findsNothing); // form reset

    final stock = await tester.runAsync(() => db.productStock(product.id));
    expect(stock, 300);
    final supplier = (await tester.runAsync(() => db.select(db.suppliers).getSingle()))!;
    expect(await tester.runAsync(() => db.supplierBalance(supplier.id)), 2000);

    // and the products tab shows the new stock
    await tapKey(tester, 'nav_products');
    expect(find.textContaining('المخزون'), findsOneWidget);

    await tester.runAsync(db.close);
  });
}
