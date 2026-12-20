import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/app_providers.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/domain/permissions.dart';
import 'package:pharmacy_system/services/update_service.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('settings: check shows the new version and up-to-date state',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    late HttpServer server;
    var version = '9.9.9';
    await tester.runAsync(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        req.response.write(jsonEncode({
          'version': version,
          'url': 'http://127.0.0.1:${server.port}/s.exe',
          'sha256': 'a' * 64,
        }));
        await req.response.close();
      });
    });
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    await pumpApp(tester, db, overrides: [
      updateServiceProvider
          .overrideWith((ref) => UpdateService(allowInsecureLoopback: true)),
    ]);
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_settings');
    await settle(tester);
    expect(find.byKey(const Key('app_version_text')), findsOneWidget);

    await enterKey(tester, 'update_url', 'http://127.0.0.1:${server.port}/latest.json');
    await tapKey(tester, 'update_check');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await settle(tester);
    expect(find.byKey(const Key('update_dialog_text')), findsOneWidget);
    await tester.tap(find.text('لاحقاً'));
    await settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('update_status'))).data,
        'يتوفر إصدار 9.9.9');

    version = '0.0.1';
    await tapKey(tester, 'update_check');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('update_status'))).data,
        startsWith('أنت على أحدث إصدار'));
    await tester.runAsync(() async {
      await server.close(force: true);
      await db.close();
    });
  });
}
