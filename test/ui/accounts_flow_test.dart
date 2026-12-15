import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/supplier_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('cashiers do not see the accounts tab', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    expect(find.byKey(const Key('nav_accounts')), findsNothing);
    await tester.runAsync(db.close);
  });

  testWidgets('owner adds a supplier, sees the debt and pays part of it',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db, username: 'homi', pin: '4821', role: roleOwner);
    final supplier = (await tester.runAsync(() async {
      final s = await SupplierRepository(db).create(name: 'شركة النيل');
      await db.into(db.supplierLedger).insert(SupplierLedgerCompanion.insert(
          supplierId: s.id, type: 'invoice', amount: 1000));
      return s;
    }))!;
    await pumpApp(tester, db);
    await loginAs(tester, 'homi', '4821');
    await tapKey(tester, 'nav_accounts');
    await tapKey(tester, 'acc_toggle'); // may land on customers first
    await settle(tester);
    // make sure the suppliers segment is selected
    await tester.tap(find.text('الموردون'));
    await settle(tester);

    expect(find.text('شركة النيل'), findsOneWidget);
    expect(find.text('1,000'), findsWidgets);
    expect(find.textContaining('إجمالي ما علينا للموردين: 1,000'), findsOneWidget);

    await tapKey(tester, 'acc_pay_0');
    await enterKey(tester, 'acc_amount', '1500');
    await tapKey(tester, 'acc_confirm');
    expect(find.textContaining('أكبر من الدين الحالي'), findsOneWidget);

    await enterKey(tester, 'acc_amount', '400');
    await tapKey(tester, 'acc_confirm');
    await settle(tester);
    expect(await tester.runAsync(() => db.supplierBalance(supplier.id)), 600);
    expect(find.textContaining('إجمالي ما علينا للموردين: 600'), findsOneWidget);

    await tester.runAsync(db.close);
  });
}
