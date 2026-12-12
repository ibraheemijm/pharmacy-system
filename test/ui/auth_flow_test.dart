import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/app_providers.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/auth_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';
import 'package:pharmacy_system/main.dart';

/// Lets real async work (database) and fake-async frames interleave.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> pumpApp(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const PharmacyApp(),
    ),
  );
  await settle(tester);
}

void main() {
  testWidgets('first run: owner setup in RTL, then lands on home', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);

    final title = find.text('إعداد حساب المالك');
    expect(title, findsOneWidget);
    expect(Directionality.of(tester.element(title)), TextDirection.rtl);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'إبراهيم');
    await tester.enterText(fields.at(1), 'homi');
    await tester.enterText(fields.at(2), '4821');
    await tester.enterText(fields.at(3), '4821');
    await tester.tap(find.text('إنشاء الحساب'));
    await settle(tester);

    expect(find.text('مرحباً، إبراهيم'), findsOneWidget);

    await tester.tap(find.text('تسجيل الخروج'));
    await settle(tester);
    expect(find.text('تسجيل الدخول'), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('login: wrong PIN shows error, right PIN enters', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = AuthRepository(db);
    await tester.runAsync(() async {
      await repo.seedDefaults();
      await repo.createUser(
        username: 'sara',
        displayName: 'سارة',
        pin: '1357',
        roleName: roleCashier,
      );
    });
    await pumpApp(tester, db);
    expect(find.text('تسجيل الدخول'), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'sara');
    await tester.enterText(fields.at(1), '0000');
    await tester.tap(find.text('دخول'));
    await settle(tester);
    expect(find.text('اسم المستخدم أو الرمز غير صحيح'), findsOneWidget);

    await tester.enterText(fields.at(1), '1357');
    await tester.tap(find.text('دخول'));
    await settle(tester);
    expect(find.text('مرحباً، سارة'), findsOneWidget);

    await tester.runAsync(db.close);
  });
}
