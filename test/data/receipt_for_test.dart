import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/auth_repository.dart';
import 'package:pharmacy_system/data/repositories/customer_repository.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/data/repositories/purchase_repository.dart';
import 'package:pharmacy_system/data/repositories/sale_repository.dart';
import 'package:pharmacy_system/data/repositories/settings_repository.dart';
import 'package:pharmacy_system/data/repositories/shift_repository.dart';
import 'package:pharmacy_system/domain/invoice_math.dart';
import 'package:pharmacy_system/domain/payment_plan.dart';
import 'package:pharmacy_system/domain/permissions.dart';

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 12, 15, 9);

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('settings round-trip', () async {
    final s = SettingsRepository(db);
    expect(await s.get('x'), isNull);
    await s.set('x', '1');
    await s.set('x', '2');
    expect(await s.get('x'), '2');
    expect((await s.all())['x'], '2');
  });

  test('receiptFor merges batches and carries payments and names', () async {
    final auth = AuthRepository(db);
    await auth.seedDefaults();
    final user = await auth.createUser(
        username: 'sara', displayName: 'سارة', pin: '1357', roleName: roleCashier);
    final shift = await ShiftRepository(db).openShift(userId: user.id, openingCash: 0);
    final products = ProductRepository(db, clock: () => now);
    final p = await products.create(const ProductInput(name: 'Panadol', units: [
      UnitInput(name: 'حبة', factor: 1, salePrice: 10),
      UnitInput(name: 'علبة', factor: 100, salePrice: 800),
    ]));
    final units = (await products.details(p.id))!.units; // box, pill
    PurchaseLineInput line(String b, DateTime e, int pills, int cost) =>
        PurchaseLineInput(
            productId: p.id,
            unitId: units[1].id,
            quantity: pills,
            batchNumber: b,
            expiryDate: e,
            lineCost: cost);
    await PurchaseRepository(db, clock: () => now).receive(PurchaseInput(
      supplierName: 'S',
      lines: [
        line('A', DateTime.utc(2027, 6, 1), 150, 300),
        line('B', DateTime.utc(2028, 6, 1), 100, 400),
      ],
    ));
    final cust = await CustomerRepository(db).create(name: 'أحمد', creditLimit: 5000);
    final settings = SettingsRepository(db);
    await settings.set(SettingKeys.pharmacyName, 'صيدلية الشمال');

    final sales = SaleRepository(db, clock: () => now);
    final inv = await sales.complete(
      shiftId: shift.id,
      userId: user.id,
      lines: [HeldLine(productId: p.id, unitId: units[0].id, quantity: 2)],
      plan: checkPayment(
        lines: const [LineInput(unitPrice: 800, quantityUnits: 2)],
        cashTendered: 1000,
        customerId: cust.id,
        customerCreditLimit: 5000,
      ).plan!,
    );
    final r = (await sales.receiptFor(inv.id, change: 0))!;
    expect(r.pharmacyName, 'صيدلية الشمال');
    expect(r.cashierName, 'سارة');
    expect(r.customerName, 'أحمد');
    expect(r.invoiceNumber, 'INV-000001');
    // 2 boxes came from two batches (150 + 50 pills) but print as one line
    expect(r.lines.single.name, 'Panadol');
    expect(r.lines.single.total, 1600);
    expect([r.total, r.cash, r.bank, r.due], [1600, 1000, 0, 600]);
    expect(await sales.receiptFor('missing'), isNull);
  });
}
