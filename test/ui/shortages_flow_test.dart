import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/domain/permissions.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('cashiers do not see the shortages tab', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    expect(find.byKey(const Key('nav_shortages')), findsNothing);
    await tester.runAsync(db.close);
  });

  testWidgets('owner sees a low product with a suggested quantity',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    await tester.runAsync(() => db.into(db.products).insert(
        ProductsCompanion.insert(name: 'Low Drug', minStock: const Value(10))));
    await pumpApp(tester, db);
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_shortages');
    await settle(tester);
    await settle(tester);
    expect(find.text('Low Drug'), findsOneWidget);
    expect(find.text('اطلب 20'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('short_count'))).data,
        '1 صنف');
    await tester.runAsync(db.close);
  });
}
