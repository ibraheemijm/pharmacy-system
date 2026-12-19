import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/settings_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

import 'test_helpers.dart';

Future<void> setMarkInFuture(WidgetTester tester, AppDatabase db) =>
    tester.runAsync(() => SettingsRepository(db).set('clock_last_seen',
        DateTime.now().add(const Duration(hours: 3)).toIso8601String()))!;

void main() {
  testWidgets('cashier sees the warning, cannot open a shift, no override',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await setMarkInFuture(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    expect(find.byKey(const Key('clock_banner_text')), findsOneWidget);
    expect(find.byKey(const Key('clock_ack')), findsNothing);

    await tapKey(tester, 'nav_shift');
    await settle(tester);
    await tapKey(tester, 'open_shift_button');
    await settle(tester);
    expect(find.textContaining('اطلب من المالك تأكيد الوقت'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.runAsync(db.close);
  });

  testWidgets('owner confirms the clock and the banner disappears',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    await setMarkInFuture(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'homi', '4821');
    expect(find.byKey(const Key('clock_banner_text')), findsOneWidget);
    await tapKey(tester, 'clock_ack');
    await settle(tester);
    await settle(tester);
    expect(find.byKey(const Key('clock_banner_text')), findsNothing);
    await tester.runAsync(db.close);
  });

  testWidgets('no warning on a normal clock', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    expect(find.byKey(const Key('clock_banner_text')), findsNothing);
    await tester.runAsync(db.close);
  });
}
