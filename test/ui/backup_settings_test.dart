import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/app_providers.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/settings_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';
import 'package:pharmacy_system/services/backup_service.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('settings: backup now creates a file and shows the time',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final dir = Directory.systemTemp.createTempSync('pharm_ui_backup_');
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    await pumpApp(
      tester,
      db,
      overrides: [
        backupServiceProvider.overrideWith(
          (ref) => BackupService(
              db, SettingsRepository(db), () async => dir),
        ),
      ],
    );
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_settings');
    await settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('backup_info'))).data,
        'لم تُؤخذ نسخة بعد');

    await tapKey(tester, 'backup_now');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await settle(tester);
    await settle(tester);
    expect(dir.listSync().whereType<File>().length, 1);
    expect(
        tester.widget<Text>(find.byKey(const Key('backup_info'))).data,
        startsWith('آخر نسخة:'));
    await tester.runAsync(db.close);
    dir.deleteSync(recursive: true);
  });
}
