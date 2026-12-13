import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/auth_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('cashier: open shift, expense, blind close with shortage',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      final repo = AuthRepository(db);
      await repo.seedDefaults();
      await repo.createUser(
        username: 'sara',
        displayName: 'سارة',
        pin: '1357',
        roleName: roleCashier,
      );
    });
    await pumpApp(tester, db);

    // log in
    await enterKey(tester, 'login_username', 'sara');
    await enterKey(tester, 'login_pin', '1357');
    await tapKey(tester, 'login_button');
    await tapKey(tester, 'nav_shift'); // lands on POS; shift tab is explicit
    expect(find.text('لا توجد وردية مفتوحة'), findsOneWidget);

    // open the shift with 5000 in the drawer
    await tapKey(tester, 'open_shift_button');
    await enterKey(tester, 'opening_cash_field', '٥٠٠٠'); // Arabic digits
    await tapKey(tester, 'confirm_open_button');
    expect(find.text('الوردية مفتوحة'), findsOneWidget);
    expect(find.text('5,000'), findsOneWidget);

    // blind count: a cashier does not see the expected cash
    expect(find.text('المتوقع في الدرج'), findsNothing);

    // record an expense of 100
    await tapKey(tester, 'expense_button');
    await enterKey(tester, 'expense_amount_field', '100');
    await tapKey(tester, 'confirm_expense_button');
    expect(find.text('مواصلات'), findsOneWidget);

    // close with 4800 counted: expected 4900 -> shortage of 100
    await tapKey(tester, 'close_shift_button');
    expect(find.text('المتوقع في الدرج'), findsNothing);
    await enterKey(tester, 'counted_cash_field', '4800');
    await tapKey(tester, 'confirm_close_button');

    expect(find.text('تقرير إغلاق الوردية'), findsOneWidget);
    expect(find.text('المتوقع في الدرج'), findsOneWidget);
    expect(find.text('4,900'), findsOneWidget);
    expect(find.text('-100'), findsOneWidget);
    expect(find.text('عجز'), findsOneWidget);

    await tapKey(tester, 'report_ok_button');
    expect(find.text('لا توجد وردية مفتوحة'), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('empty or invalid amounts show an error and keep the dialog',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      final repo = AuthRepository(db);
      await repo.seedDefaults();
      await repo.createUser(
        username: 'sara',
        displayName: 'سارة',
        pin: '1357',
        roleName: roleCashier,
      );
    });
    await pumpApp(tester, db);
    await enterKey(tester, 'login_username', 'sara');
    await enterKey(tester, 'login_pin', '1357');
    await tapKey(tester, 'login_button');
    await tapKey(tester, 'nav_shift'); // lands on POS; shift tab is explicit

    await tapKey(tester, 'open_shift_button');
    await enterKey(tester, 'opening_cash_field', '12.5');
    await tapKey(tester, 'confirm_open_button');
    expect(find.text('أدخل مبلغاً صحيحاً (أرقام فقط)'), findsOneWidget);
    expect(find.text('فتح وردية'), findsWidgets); // dialog still open

    await tester.runAsync(db.close);
  });
}
