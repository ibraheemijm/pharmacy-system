import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/domain/permissions.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('owner pastes a CSV, previews and imports', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    await pumpApp(tester, db);
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_products');
    await settle(tester);

    await tapKey(tester, 'import_products_button');
    await settle(tester);
    await enterKey(tester, 'imp_text', 'name,price\nAlpha,100\n,5\nBeta,200');
    await tapKey(tester, 'imp_preview_btn');
    await settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('imp_preview'))).data,
        'صالح للاستيراد: 2 · أخطاء: 1');

    await tapKey(tester, 'imp_run');
    await settle(tester);
    await settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('imp_report'))).data,
        'تم إنشاء 2 · تخطّي 0 · فشل 0');
    final n = await tester.runAsync(() => db.select(db.products).get());
    expect(n!.length, 2);
    await tester.runAsync(db.close);
  });
}
