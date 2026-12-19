import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/app_providers.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/auth_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';
import 'package:pharmacy_system/main.dart';

/// Lets real async work (database) and fake-async frames interleave.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> pumpApp(
  WidgetTester tester,
  AppDatabase db, {
  List<Override> overrides = const [],
}) async {
  // A desktop-sized window, like the real app (the default 800x600 is a phone).
  tester.view.physicalSize = const Size(1366, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db), ...overrides],
      child: const PharmacyApp(),
    ),
  );
  await settle(tester);
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

Future<void> enterKey(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.enterText(finder, text);
  await tester.pump();
}

/// Seeds the default roles and one user (cashier `sara` / 1357 by default).
Future<void> seedUser(
  WidgetTester tester,
  AppDatabase db, {
  String username = 'sara',
  String pin = '1357',
  String role = roleCashier,
}) {
  return tester.runAsync(() async {
    final repo = AuthRepository(db);
    await repo.seedDefaults();
    await repo.createUser(
      username: username,
      displayName: username,
      pin: pin,
      roleName: role,
    );
  }) as Future<void>;
}

Future<void> loginAs(WidgetTester tester, String username, String pin) async {
  await enterKey(tester, 'login_username', username);
  await enterKey(tester, 'login_pin', pin);
  await tapKey(tester, 'login_button');
}
