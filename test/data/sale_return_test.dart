import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/auth_repository.dart';
import 'package:pharmacy_system/data/repositories/customer_repository.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/data/repositories/purchase_repository.dart';
import 'package:pharmacy_system/data/repositories/sale_repository.dart';
import 'package:pharmacy_system/data/repositories/shift_repository.dart';
import 'package:pharmacy_system/domain/invoice_math.dart';
import 'package:pharmacy_system/domain/payment_plan.dart';
import 'package:pharmacy_system/domain/permissions.dart';

void main() {
  late AppDatabase db;
  late SaleRepository sales;
  late ShiftRepository shifts;
  late User user;
  late Shift shift;
  late Product product;
  late List<ProductUnit> units; // 0 = box(100), 1 = strip(10), 2 = pill
  final now = DateTime.utc(2026, 12, 14, 9);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final auth = AuthRepository(db);
    await auth.seedDefaults();
    user = await auth.createUser(
        username: 'sara', displayName: 'sara', pin: '1357', roleName: roleCashier);
    sales = SaleRepository(db, clock: () => now);
    shifts = ShiftRepository(db);
    shift = await shifts.openShift(userId: user.id, openingCash: 0);
    final products = ProductRepository(db, clock: () => now);
    product = await products.create(const ProductInput(name: 'Panadol', units: [
      UnitInput(name: 'حبة', factor: 1, salePrice: 10),
      UnitInput(name: 'شريط', factor: 10, salePrice: 90),
      UnitInput(name: 'علبة', factor: 100, salePrice: 800),
    ]));
    units = (await products.details(product.id))!.units;
    await PurchaseRepository(db, clock: () => now).receive(PurchaseInput(
      supplierName: 'S',
      lines: [
        PurchaseLineInput(
          productId: product.id,
          unitId: units[0].id,
          quantity: 2,
          batchNumber: 'B1',
          expiryDate: DateTime.utc(2028, 1, 1),
          lineCost: 1000, // 200 pills
        ),
      ],
    ));
  });
  tearDown(() => db.close());

  PaymentPlan plan(int price, int qty,
          {int discount = 0, int cash = -1, String? customer, int limit = 0}) =>
      checkPayment(
        lines: [LineInput(unitPrice: price, quantityUnits: qty)],
        discount: discount,
        cashTendered: cash,
        customerId: customer,
        customerCreditLimit: limit,
      ).plan!;

  Future<Invoice> sell(int unit, int qty, PaymentPlan p) => sales.complete(
        shiftId: shift.id,
        userId: user.id,
        lines: [HeldLine(productId: product.id, unitId: units[unit].id, quantity: qty)],
        plan: p,
      );

  Future<SalesReturn> giveBack(Invoice inv, String itemId, int base) =>
      sales.returnItems(
        invoiceId: inv.id,
        shiftId: shift.id,
        userId: user.id,
        lines: [ReturnLineInput(itemId, base)],
        reason: 'خطأ',
      );

  test('findInvoice accepts several spellings', () async {
    final inv = await sell(1, 2, plan(90, 2, cash: 180));
    for (final q in ['INV-000001', 'inv-1', '1', '١']) {
      expect((await sales.findInvoice(q))!.invoice.id, inv.id, reason: q);
    }
    expect(await sales.findInvoice('99'), isNull);
    expect(await sales.findInvoice('abc'), isNull);
    final d = (await sales.findInvoice('1'))!;
    expect(d.items.single.productName, 'Panadol');
    expect(d.items.single.remainingBase, 20);
  });

  test('partial return: stock back to the same batch, cash refunded', () async {
    final inv = await sell(1, 2, plan(90, 2, cash: 180)); // 20 pills, cost 100
    final item = await db.select(db.invoiceItems).getSingle();
    expect(item.costAmount, 100);
    final batchId = item.batchId;
    expect(await db.batchStock(batchId), 180);

    final ret = await giveBack(inv, item.id, 10); // one strip
    expect(ret.totalRefund, 90);
    expect(await db.batchStock(batchId), 190);
    final move = await (db.select(db.stockMovements)
          ..where((m) => m.type.equals('return')))
        .getSingle();
    expect([move.batchId, move.quantityBase, move.costAmount], [batchId, 10, 50]);

    final f = await shifts.figures(shift.id);
    expect([f.cashReceived, f.cashRefunded], [180, 90]);
    final d = (await sales.findInvoice('1'))!;
    expect(d.items.single.returnedBase, 10);
    expect(d.items.single.remainingBase, 10);
  });

  test('returning in pieces refunds exactly the line total', () async {
    final inv = await sell(1, 3, plan(90, 3, discount: 10, cash: 260)); // 30 pills
    final item = await db.select(db.invoiceItems).getSingle();
    expect(item.lineTotal, 260);
    var refunded = 0;
    for (final q in [7, 11, 12]) {
      refunded += (await giveBack(inv, item.id, q)).totalRefund;
    }
    expect(refunded, 260); // no rounding leak
    final returned = await db.select(db.salesReturnItems).get();
    expect(returned.fold<int>(0, (s, r) => s + r.costAmount), item.costAmount);
    expect(await db.batchStock(item.batchId), 200);
  });

  test('cannot return more than was sold, twice, or nothing', () async {
    final inv = await sell(1, 1, plan(90, 1, cash: 90));
    final item = await db.select(db.invoiceItems).getSingle();
    await expectLater(giveBack(inv, item.id, 11), throwsA(isA<InvalidReturnException>()));
    await giveBack(inv, item.id, 6);
    await expectLater(giveBack(inv, item.id, 5), throwsA(isA<InvalidReturnException>()));
    await giveBack(inv, item.id, 4);
    await expectLater(giveBack(inv, item.id, 1), throwsA(isA<InvalidReturnException>()));
    await expectLater(
      sales.returnItems(
          invoiceId: inv.id, shiftId: shift.id, userId: user.id, lines: const []),
      throwsA(isA<InvalidReturnException>()),
    );
    expect(await db.batchStock(item.batchId), 200);
  });

  test('a failed return writes nothing', () async {
    final inv = await sell(1, 2, plan(90, 2, cash: 180));
    final item = await db.select(db.invoiceItems).getSingle();
    await expectLater(
      sales.returnItems(
        invoiceId: inv.id,
        shiftId: shift.id,
        userId: user.id,
        lines: [ReturnLineInput(item.id, 5), const ReturnLineInput('nope', 1)],
      ),
      throwsA(isA<InvalidReturnException>()),
    );
    expect(await db.select(db.salesReturns).get(), isEmpty);
    expect(await db.select(db.salesReturnItems).get(), isEmpty);
    expect(await db.batchStock(item.batchId), 180);
  });

  test('credit invoice: refund cancels the debt before any cash goes out',
      () async {
    final c = await CustomerRepository(db).create(name: 'أحمد', creditLimit: 5000);
    // 800 total, 300 cash, 500 on credit
    final inv = await sell(2, 1, plan(800, 1, cash: 300, customer: c.id, limit: 5000));
    final item = await db.select(db.invoiceItems).getSingle();
    expect(await db.customerBalance(c.id), 500);

    // 30 pills of 100 = 240 refund: all of it reduces the debt
    await giveBack(inv, item.id, 30);
    expect(await db.customerBalance(c.id), 260);
    expect((await shifts.figures(shift.id)).cashRefunded, 0);

    // another 60 pills = 480: 260 cancels the rest of the debt, 220 in cash
    await giveBack(inv, item.id, 60);
    expect(await db.customerBalance(c.id), 0);
    expect((await shifts.figures(shift.id)).cashRefunded, 220);
  });

  test('needs an open shift and an existing invoice', () async {
    final inv = await sell(1, 1, plan(90, 1, cash: 90));
    final item = await db.select(db.invoiceItems).getSingle();
    await expectLater(
      sales.returnItems(
          invoiceId: 'missing',
          shiftId: shift.id,
          userId: user.id,
          lines: [ReturnLineInput(item.id, 1)]),
      throwsA(isA<InvalidReturnException>()),
    );
    await shifts.closeShift(
        shiftId: shift.id, countedCash: 90, closedByUserId: user.id);
    await expectLater(giveBack(inv, item.id, 1), throwsA(isA<ShiftNotOpenException>()));
  });

  test('audit trail', () async {
    final inv = await sell(1, 1, plan(90, 1, cash: 90));
    final item = await db.select(db.invoiceItems).getSingle();
    await giveBack(inv, item.id, 1);
    final actions = (await db.select(db.auditLog).get()).map((a) => a.action);
    expect(actions, contains('invoice.return'));
  });
}
