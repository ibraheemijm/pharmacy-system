import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/auth_repository.dart';
import 'package:pharmacy_system/data/repositories/customer_repository.dart';
import 'package:pharmacy_system/data/repositories/shift_repository.dart';
import 'package:pharmacy_system/data/repositories/supplier_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

void main() {
  late AppDatabase db;
  late SupplierRepository suppliers;
  late CustomerRepository customers;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    suppliers = SupplierRepository(db);
    customers = CustomerRepository(db);
  });
  tearDown(() => db.close());

  Future<void> owe(String supplierId, int amount) =>
      db.into(db.supplierLedger).insert(SupplierLedgerCompanion.insert(
          supplierId: supplierId, type: 'invoice', amount: amount));

  test('supplier create/update/search with balances, biggest debt first', () async {
    final a = await suppliers.create(name: 'شركة النيل', phone: '٠٩١٢٣');
    final b = await suppliers.create(name: 'الأمل', notes: 'نقدي');
    await owe(a.id, 500);
    await owe(b.id, 900);
    final all = await suppliers.search('');
    expect(all.map((s) => s.supplier.name), ['الأمل', 'شركة النيل']);
    expect(all.first.balance, 900);
    expect((await suppliers.search('0912')).single.supplier.name, 'شركة النيل');
    expect((await suppliers.search('النيل')).single.balance, 500);

    final u = await suppliers.update(a.id, name: 'النيل الأزرق', phone: '0999');
    expect([u.name, u.phone], ['النيل الأزرق', '0999']);
    expect(() => suppliers.create(name: ' '), throwsArgumentError);
    await expectLater(suppliers.update('nope', name: 'x'), throwsStateError);
  });

  test('paying a supplier reduces the debt, never below zero', () async {
    final s = await suppliers.create(name: 'S');
    await owe(s.id, 1000);
    await suppliers.pay(s.id, amount: 400, note: 'دفعة أولى');
    expect(await db.supplierBalance(s.id), 600);
    await expectLater(suppliers.pay(s.id, amount: 601),
        throwsA(isA<InvalidPaymentException>()));
    expect(() => suppliers.pay(s.id, amount: 0),
        throwsA(isA<InvalidPaymentException>()));
    await suppliers.pay(s.id, amount: 600);
    expect(await db.supplierBalance(s.id), 0);
    final st = await suppliers.statement(s.id);
    expect(st.map((e) => e.type), containsAll(['invoice', 'payment']));
    expect(st.where((e) => e.note == 'دفعة أولى'), hasLength(1));
    final actions = (await db.select(db.auditLog).get()).map((a) => a.action);
    expect(actions, containsAll(['supplier.create', 'supplier.pay']));
  });

  test('customer payment: ledger, drawer cash and bank', () async {
    final auth = AuthRepository(db);
    await auth.seedDefaults();
    final user = await auth.createUser(
        username: 'sara', displayName: 'sara', pin: '1357', roleName: roleCashier);
    final shifts = ShiftRepository(db);
    final shift = await shifts.openShift(userId: user.id, openingCash: 100);
    final c = await customers.create(name: 'أحمد', creditLimit: 5000);
    await db.into(db.customerLedger).insert(CustomerLedgerCompanion.insert(
        customerId: c.id, type: 'invoice', amount: 700));

    await customers.receivePayment(c.id, amount: 300, shiftId: shift.id);
    await customers.receivePayment(c.id,
        amount: 100, shiftId: shift.id, method: 'bank', note: 'تحويل');
    expect(await db.customerBalance(c.id), 300);
    final f = await shifts.figures(shift.id);
    expect([f.cashReceived, f.bankNet], [300, 100]);
    expect((await customers.statement(c.id)).map((e) => e.type),
        containsAll(['invoice', 'payment']));

    await expectLater(customers.receivePayment(c.id, amount: 301, shiftId: shift.id),
        throwsA(isA<InvalidPaymentException>()));
    expect(() => customers.receivePayment(c.id, amount: 0, shiftId: shift.id),
        throwsA(isA<InvalidPaymentException>()));
    expect(
        () => customers.receivePayment(c.id,
            amount: 5, shiftId: shift.id, method: 'gold'),
        throwsArgumentError);

    await shifts.closeShift(shiftId: shift.id, countedCash: 400, closedByUserId: user.id);
    await expectLater(customers.receivePayment(c.id, amount: 10, shiftId: shift.id),
        throwsA(isA<ShiftNotOpenException>()));
    expect(await db.customerBalance(c.id), 300);
  });
}
