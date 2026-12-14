import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/data/repositories/purchase_repository.dart';
import 'package:pharmacy_system/domain/payment_plan.dart';
import 'package:pharmacy_system/domain/invoice_math.dart';
import 'package:pharmacy_system/data/repositories/sale_repository.dart';
import 'package:pharmacy_system/data/repositories/shift_repository.dart';
import 'package:pharmacy_system/data/repositories/auth_repository.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('find an invoice and return part of it', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await seedUser(tester, db);
    await tester.runAsync(() async {
      final session = (await AuthRepository(db).login('sara', '1357'))!;
      final shift = await ShiftRepository(db)
          .openShift(userId: session.user.id, openingCash: 0);
      final products = ProductRepository(db);
      final p = await products.create(const ProductInput(name: 'Panadol', units: [
        UnitInput(name: 'حبة', factor: 1, salePrice: 10),
        UnitInput(name: 'شريط', factor: 10, salePrice: 90),
      ]));
      final units = (await products.details(p.id))!.units; // strip, pill
      await PurchaseRepository(db).receive(PurchaseInput(supplierName: 'S', lines: [
        PurchaseLineInput(
          productId: p.id,
          unitId: units[1].id,
          quantity: 100,
          batchNumber: 'B',
          expiryDate: DateTime.now().add(const Duration(days: 400)),
          lineCost: 500,
        ),
      ]));
      await SaleRepository(db).complete(
        shiftId: shift.id,
        userId: session.user.id,
        lines: [HeldLine(productId: p.id, unitId: units[0].id, quantity: 3)],
        plan: checkPayment(
          lines: const [LineInput(unitPrice: 90, quantityUnits: 3)],
          cashTendered: 270,
        ).plan!,
      );
    });
    await pumpApp(tester, db);
    await loginAs(tester, 'sara', '1357');
    await tapKey(tester, 'nav_returns');

    await enterKey(tester, 'ret_number', '99');
    await tapKey(tester, 'ret_search');
    expect(find.text('لم أجد فاتورة بهذا الرقم'), findsOneWidget);

    await enterKey(tester, 'ret_number', 'INV-000001');
    await tapKey(tester, 'ret_search');
    expect(find.byKey(const Key('ret_item_0')), findsOneWidget);
    expect(find.textContaining('المتبقي للإرجاع 3'), findsOneWidget);

    await enterKey(tester, 'ret_qty_0', '5');
    await tapKey(tester, 'ret_confirm');
    expect(find.textContaining('أكبر من المتبقي'), findsOneWidget);

    await enterKey(tester, 'ret_qty_0', '1');
    await enterKey(tester, 'ret_reason', 'علبة تالفة');
    await tapKey(tester, 'ret_confirm');
    expect(find.text('تم الإرجاع — قيمة المرتجع 90'), findsOneWidget);
    expect(find.textContaining('المتبقي للإرجاع 2'), findsOneWidget);

    await tester.runAsync(db.close);
  });
}
