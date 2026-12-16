import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/domain/permissions.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('cashiers do not see the expired tab', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    expect(find.byKey(const Key('nav_expired')), findsNothing);
    await tester.runAsync(db.close);
  });

  testWidgets('owner writes off an expired batch', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    final batchId = (await tester.runAsync(() async {
      final p = await db.into(db.products).insertReturning(
          ProductsCompanion.insert(name: 'Old Drug', searchKey: const Value('old drug')));
      final b = await db.into(db.batches).insertReturning(BatchesCompanion.insert(
            productId: p.id,
            batchNumber: 'X1',
            expiryDate: DateTime.utc(2020, 1, 1),
            costTotal: 500,
            qtyReceivedBase: 10,
          ));
      await db.into(db.stockMovements).insert(StockMovementsCompanion.insert(
          batchId: b.id,
          productId: p.id,
          type: 'purchase',
          quantityBase: 10,
          costAmount: const Value(500)));
      return b.id;
    }))!;
    await pumpApp(tester, db);
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_expired');
    await settle(tester);
    await settle(tester);

    expect(find.text('Old Drug'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('exp_total'))).data,
        'القيمة المحددة: 500');
    await tapKey(tester, 'exp_writeoff');
    await settle(tester);
    expect(find.byKey(const Key('exp_dialog_text')), findsOneWidget);
    await tapKey(tester, 'exp_dialog_ok');
    await settle(tester);
    await settle(tester);

    expect(await tester.runAsync(() => db.batchStock(batchId)), 0);
    expect(find.byKey(const Key('exp_empty')), findsOneWidget);
    await tester.runAsync(db.close);
  });
}
