import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/data/repositories/purchase_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('cashiers do not see the count tab', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    expect(find.byKey(const Key('nav_count')), findsNothing);
    await tester.runAsync(db.close);
  });

  testWidgets('owner counts stock, sees the difference and approves',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    final batchId = (await tester.runAsync(() async {
      final products = ProductRepository(db);
      final p = await products.create(const ProductInput(
        name: 'Panadol',
        units: [UnitInput(name: 'حبة', factor: 1), UnitInput(name: 'علبة', factor: 100)],
      ));
      final units = (await products.details(p.id))!.units;
      final r = await PurchaseRepository(db).receive(PurchaseInput(
        supplierName: 'S',
        lines: [
          PurchaseLineInput(
            productId: p.id,
            unitId: units[0].id,
            quantity: 2,
            batchNumber: 'B1',
            expiryDate: DateTime.now().add(const Duration(days: 400)),
            lineCost: 1000,
          ),
        ],
      ));
      return r.batchIds.single;
    }))!;
    await pumpApp(tester, db);
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_count');
    await settle(tester);

    await tapKey(tester, 'count_start');
    await settle(tester);
    await settle(tester);
    expect(find.textContaining('Panadol'), findsOneWidget);

    final item = (await tester.runAsync(() => db.select(db.stockCountItems).getSingle()))!;
    await enterKey(tester, 'count_in_${item.id}', '190');
    await settle(tester);
    await settle(tester);
    expect(tester.widget<Text>(find.byKey(Key('count_diff_${item.id}'))).data,
        '-10 (-50)');

    await tapKey(tester, 'count_approve');
    await settle(tester);
    expect(find.byKey(const Key('count_dialog_text')), findsOneWidget);
    await tapKey(tester, 'count_dialog_ok');
    await settle(tester);
    await settle(tester);

    expect(await tester.runAsync(() => db.batchStock(batchId)), 190);
    expect(find.byKey(const Key('count_start')), findsOneWidget);
    await tester.runAsync(db.close);
  });
}
