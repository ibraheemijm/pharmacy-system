import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/app_providers.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/domain/app_version.dart';
import 'package:pharmacy_system/domain/permissions.dart';
import 'package:pharmacy_system/services/update_service.dart';

import 'test_helpers.dart';

/// flutter_test blocks real HTTP (every request gets a 400), so the network
/// part is covered in test/services/update_service_test.dart and the UI uses
/// a fake service.
class _FakeUpdates extends UpdateService {
  UpdateInfo? next;
  String? askedUrl;

  @override
  Future<UpdateInfo?> check(String manifestUrl, String current) async {
    askedUrl = manifestUrl;
    return next;
  }
}

void main() {
  testWidgets('settings: check shows the new version and up-to-date state',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final fake = _FakeUpdates()
      ..next = UpdateInfo(
        version: const AppVersion(9, 9, 9),
        url: Uri.parse('https://example.com/setup.exe'),
        sha256: 'a' * 64,
        notes: 'ميزات جديدة',
      );
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    await pumpApp(tester, db, overrides: [
      updateServiceProvider.overrideWith((ref) => fake),
    ]);
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_settings');
    await settle(tester);
    expect(find.byKey(const Key('app_version_text')), findsOneWidget);

    await enterKey(tester, 'update_url', 'https://example.com/latest.json');
    await tapKey(tester, 'update_check');
    await settle(tester);
    await settle(tester);
    expect(fake.askedUrl, 'https://example.com/latest.json');
    expect(find.byKey(const Key('update_dialog_text')), findsOneWidget);
    await tester.tap(find.text('لاحقاً'));
    await settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('update_status'))).data,
        'يتوفر إصدار 9.9.9');

    fake.next = null;
    await tapKey(tester, 'update_check');
    await settle(tester);
    await settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('update_status'))).data,
        startsWith('أنت على أحدث إصدار'));
    await tester.runAsync(db.close);
  });
}
