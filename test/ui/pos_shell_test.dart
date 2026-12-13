import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';

import 'test_helpers.dart';

/// Moves keyboard focus to the HomeShell root, as if the user clicked on
/// empty space, so shortcuts are tested without relying on autofocus.
Future<void> focusHome(WidgetTester tester) async {
  Focus.of(tester.element(find.byKey(const Key('home_nav')))).requestFocus();
  await tester.pump();
}

Future<void> openShiftWith(WidgetTester tester, String cash) async {
  await tapKey(tester, 'nav_shift');
  await tapKey(tester, 'open_shift_button');
  await enterKey(tester, 'opening_cash_field', cash);
  await tapKey(tester, 'confirm_open_button');
}

void main() {
  testWidgets('navigation: POS needs an open shift, then shows the skeleton',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');

    // lands on POS, blocked until a shift is open
    expect(find.text('افتح وردية أولاً'), findsOneWidget);
    expect(find.byKey(const Key('pos_search_field')), findsNothing);

    await tapKey(tester, 'goto_shift_button');
    expect(find.text('لا توجد وردية مفتوحة'), findsOneWidget);

    await openShiftWith(tester, '1000');
    expect(find.text('الوردية مفتوحة'), findsOneWidget);

    await tapKey(tester, 'nav_pos');
    expect(find.byKey(const Key('pos_search_field')), findsOneWidget);
    expect(find.text('السلة فارغة'), findsOneWidget);
    expect(find.textContaining('F9 إغلاق الوردية'), findsOneWidget);

    await tapKey(tester, 'nav_shift');
    expect(find.text('الوردية مفتوحة'), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('Esc returns focus to the POS search field', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    await openShiftWith(tester, '0');
    await tapKey(tester, 'nav_pos');

    final node = tester
        .widget<TextField>(find.byKey(const Key('pos_search_field')))
        .focusNode!;
    await focusHome(tester);
    expect(node.hasFocus, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(node.hasFocus, isTrue);

    await tester.runAsync(db.close);
  });

  testWidgets('F9 closes the shift from the POS tab; again with none open',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    await openShiftWith(tester, '1000');
    await tapKey(tester, 'nav_pos');

    await focusHome(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await settle(tester);
    expect(find.byKey(const Key('counted_cash_field')), findsOneWidget);

    await enterKey(tester, 'counted_cash_field', '1000');
    await tapKey(tester, 'confirm_close_button');
    expect(find.text('تقرير إغلاق الوردية'), findsOneWidget);
    expect(find.text('مطابق'), findsOneWidget);
    await tapKey(tester, 'report_ok_button');
    expect(find.text('افتح وردية أولاً'), findsOneWidget);

    // nothing left to close
    await focusHome(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await settle(tester);
    expect(find.text('لا توجد وردية لإغلاقها'), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('F9 also works while the search field has focus', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    await openShiftWith(tester, '0');
    await tapKey(tester, 'nav_pos');

    final node = tester
        .widget<TextField>(find.byKey(const Key('pos_search_field')))
        .focusNode!;
    node.requestFocus();
    await tester.pump();
    expect(node.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await settle(tester);
    expect(find.byKey(const Key('counted_cash_field')), findsOneWidget);

    await tester.runAsync(db.close);
  });
}
