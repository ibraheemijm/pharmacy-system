import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('label dialog: needs a barcode, then offers size and copies',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    final ids = (await tester.runAsync(() async {
      final repo = ProductRepository(db);
      final a = await repo.create(const ProductInput(
          name: 'NoCode', units: [UnitInput(name: 'حبة', factor: 1)]));
      final b = await repo.create(const ProductInput(
          name: 'WithCode',
          barcodes: ['4006381333931'],
          units: [UnitInput(name: 'حبة', factor: 1, salePrice: 50)]));
      return [a.id, b.id];
    }))!;
    await pumpApp(tester, db);
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_products');
    await settle(tester);

    await tapKey(tester, 'label_${ids[0]}');
    await settle(tester);
    expect(find.byKey(const Key('lbl_no_barcode')), findsOneWidget);
    await tester.tap(find.text('إغلاق'));
    await settle(tester);

    await tapKey(tester, 'label_${ids[1]}');
    await settle(tester);
    expect(find.byKey(const Key('lbl_size')), findsOneWidget);
    expect(find.byKey(const Key('lbl_copies')), findsOneWidget);
    expect(find.byKey(const Key('lbl_price')), findsOneWidget);
    await tester.runAsync(db.close);
  });
}
