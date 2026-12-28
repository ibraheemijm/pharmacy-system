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
  late Product panadol;
  late List<ProductUnit> units; // index 0 = box, 1 = strip, 2 = pill (biggest first)
  late String b1; // expires first, 150 base, cost 300
  late String b2; // expires later, 100 base, cost 400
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
    panadol = await products.create(const ProductInput(
      name: 'Panadol',
      units: [
        UnitInput(name: 'حبة', factor: 1, salePrice: 10),
        UnitInput(name: 'شريط', factor: 10, salePrice: 90),
        UnitInput(name: 'علبة', factor: 100, salePrice: 800),
      ],
    ));
    units = (await products.details(panadol.id))!.units;
    final purchases = PurchaseRepository(db, clock: () => now);
    PurchaseLineInput line(String batch, DateTime exp, int pills, int cost) =>
        PurchaseLineInput(
          productId: panadol.id,
          unitId: units[2].id, // pill
          quantity: pills,
          batchNumber: batch,
          expiryDate: exp,
          lineCost: cost,
        );
    final r = await purchases.receive(PurchaseInput(supplierName: 'S', lines: [
      line('B1', DateTime.utc(2027, 6, 1), 150, 300),
      line('B2', DateTime.utc(2028, 6, 1), 100, 400),
    ]));
    b1 = r.batchIds[0];
    b2 = r.batchIds[1];
  });
  tearDown(() => db.close());

  HeldLine sell(int unit, int qty) =>
      HeldLine(productId: panadol.id, unitId: units[unit].id, quantity: qty);

  PaymentPlan plan(
    List<(int price, int qty)> lines, {
    int discount = 0,
    int cash = -1,
    int bank = 0,
    String? customerId,
    int limit = 0,
  }) =>
      checkPayment(
        lines: [for (final l in lines) LineInput(unitPrice: l.$1, quantityUnits: l.$2)],
        discount: discount,
        cashTendered: cash,
        bank: bank,
        customerId: customerId,
        customerCreditLimit: limit,
      ).plan!;

  Future<Invoice> complete(List<HeldLine> lines, PaymentPlan p) => sales.complete(
      shiftId: shift.id, userId: user.id, lines: lines, plan: p);

  test('simple cash sale: invoice, item, movement, payment, drawer', () async {
    final inv = await complete([sell(1, 1)], plan([(90, 1)], cash: 90));
    expect(inv.invoiceNumber, 'INV-000001');
    expect(inv.status, 'completed');
    expect([inv.subtotal, inv.total, inv.paidTotal, inv.dueAmount], [90, 90, 90, 0]);

    final item = await db.select(db.invoiceItems).getSingle();
    expect(item.batchId, b1); // FEFO: earliest expiry
    expect([item.unitName, item.unitFactor, item.quantityUnits, item.quantityBase],
        ['شريط', 10, 1, 10]);
    expect([item.unitPrice, item.lineTotal, item.costAmount], [90, 90, 20]); // 300*10/150

    expect(await db.batchStock(b1), 140);
    final moves = await (db.select(db.stockMovements)
          ..where((m) => m.type.equals('sale')))
        .get();
    expect([moves.single.quantityBase, moves.single.costAmount], [-10, -20]);

    final f = await shifts.figures(shift.id);
    expect([f.cashReceived, f.salesCount, f.salesTotal], [90, 1, 90]);
  });

  test('FEFO spans two batches; lines add up exactly', () async {
    final inv = await complete([sell(0, 2)],
        plan([(800, 2)], cash: 1600));
    expect(inv.total, 1600);
    final items = await (db.select(db.invoiceItems)
          ..where((i) => i.invoiceId.equals(inv.id)))
        .get();
    expect(items, hasLength(2));
    final byBatch = {for (final i in items) i.batchId: i};
    expect(byBatch[b1]!.quantityBase, 150);
    expect(byBatch[b2]!.quantityBase, 50);
    // 150 is not a whole number of boxes, so it is recorded in pills
    expect([byBatch[b1]!.unitName, byBatch[b1]!.quantityUnits], ['حبة', 150]);
    expect(items.fold<int>(0, (s, i) => s + i.lineTotal), 1600);
    expect(byBatch[b1]!.costAmount, 300); // the whole remaining batch cost
    expect(byBatch[b2]!.costAmount, 200); // 400 * 50/100
    expect(await db.batchStock(b1), 0);
    expect(await db.batchStock(b2), 50);
    expect(await db.productStock(panadol.id), 50);
  });

  test('discount is carried to the items and totals', () async {
    final inv = await complete([sell(0, 1)],
        plan([(800, 1)], discount: 100, cash: 700));
    expect([inv.subtotal, inv.discountTotal, inv.total], [800, 100, 700]);
    final item = await db.select(db.invoiceItems).getSingle();
    expect([item.discount, item.lineTotal], [100, 700]);
    expect((await shifts.figures(shift.id)).cashReceived, 700);
  });

  test('change is not drawer cash; split with bank', () async {
    await complete([sell(0, 1)], plan([(800, 1)], cash: 1000)); // 200 back
    await complete([sell(1, 2)], plan([(90, 2)], cash: 80, bank: 100));
    final f = await shifts.figures(shift.id);
    expect(f.cashReceived, 800 + 80);
    expect(f.bankNet, 100);
  });

  test('credit sale writes the customer ledger', () async {
    final c = await CustomerRepository(db).create(name: 'أحمد', creditLimit: 5000);
    final inv = await complete([sell(0, 1)],
        plan([(800, 1)], cash: 300, customerId: c.id, limit: 5000));
    expect([inv.paidTotal, inv.dueAmount, inv.customerId], [300, 500, c.id]);
    expect(await db.customerBalance(c.id), 500);
    final pays = await db.select(db.payments).get();
    expect(pays.single.amount, 300);
  });

  test('not enough stock: nothing is written at all', () async {
    final before = (await db.select(db.stockMovements).get()).length;
    await expectLater(
      complete([sell(0, 3)], plan([(800, 3)], cash: 2400)), // 300 > 250
      throwsA(isA<InsufficientStockException>()),
    );
    expect(await db.select(db.invoices).get(), isEmpty);
    expect(await db.select(db.invoiceItems).get(), isEmpty);
    expect(await db.select(db.payments).get(), isEmpty);
    expect((await db.select(db.stockMovements).get()).length, before);
  });

  test('a second line failing rolls back the first', () async {
    final other = await ProductRepository(db, clock: () => now).create(
        const ProductInput(
            name: 'Empty',
            units: [UnitInput(name: 'علبة', factor: 1, salePrice: 50)]));
    final otherUnit = (await ProductRepository(db).details(other.id))!.units.single;
    await expectLater(
      complete(
        [sell(1, 1), HeldLine(productId: other.id, unitId: otherUnit.id, quantity: 1)],
        plan([(90, 1), (50, 1)], cash: 140),
      ),
      throwsA(isA<InsufficientStockException>()),
    );
    expect(await db.batchStock(b1), 150);
    expect(await db.select(db.invoices).get(), isEmpty);
  });

  test('expired batches are never sold', () async {
    final late = SaleRepository(db, clock: () => DateTime.utc(2027, 6, 2));
    // B1 expired on 2027-06-01; only B2 (100) is sellable
    await expectLater(
      late.complete(
          shiftId: shift.id,
          userId: user.id,
          lines: [sell(0, 2)],
          plan: plan([(800, 2)], cash: 1600)),
      throwsA(isA<InsufficientStockException>()),
    );
    final inv = await late.complete(
        shiftId: shift.id,
        userId: user.id,
        lines: [sell(0, 1)],
        plan: plan([(800, 1)], cash: 800));
    final item = await (db.select(db.invoiceItems)
          ..where((i) => i.invoiceId.equals(inv.id)))
        .getSingle();
    expect(item.batchId, b2);
  });

  test('price mismatch, bad plan and closed shift are refused', () async {
    await expectLater(
      complete([sell(0, 1)], plan([(700, 1)], cash: 700)),
      throwsA(isA<PriceChangedException>()),
    );
    expect(
      () => sales.complete(
        shiftId: shift.id,
        userId: user.id,
        lines: [sell(0, 1)],
        plan: const PaymentPlan(
            subtotal: 800, discount: 0, total: 800, cash: 100, bank: 0, change: 0, due: 0),
      ),
      throwsArgumentError,
    );
    await shifts.closeShift(
        shiftId: shift.id, countedCash: 0, closedByUserId: user.id);
    await expectLater(
      complete([sell(0, 1)], plan([(800, 1)], cash: 800)),
      throwsA(isA<ShiftNotOpenException>()),
    );
  });

  test('numbers increase and the audit trail records the sale', () async {
    await complete([sell(1, 1)], plan([(90, 1)], cash: 90));
    final second = await complete([sell(1, 1)], plan([(90, 1)], cash: 90));
    expect(second.invoiceNumber, 'INV-000002');
    final actions = (await db.select(db.auditLog).get()).map((a) => a.action);
    expect(actions.where((a) => a == 'invoice.complete'), hasLength(2));
  });

  test('the repository itself refuses malformed plans and quantities', () async {
    final good = plan([(90, 1)], cash: 90);
    PaymentPlan tweak({int? cash, int? bank, int? due, int? discount, int? total, int? subtotal}) =>
        PaymentPlan(
          subtotal: subtotal ?? good.subtotal,
          discount: discount ?? good.discount,
          total: total ?? good.total,
          cash: cash ?? good.cash,
          bank: bank ?? good.bank,
          change: 0,
          due: due ?? good.due,
          customerId: 'whoever',
        );
    // negative cash balanced by credit (would fake a payout)
    expect(() => complete([sell(1, 1)], tweak(cash: -50, due: 140)), throwsArgumentError);
    // negative bank balanced by cash
    expect(() => complete([sell(1, 1)], tweak(cash: 190, bank: -100)), throwsArgumentError);
    // total that is not subtotal - discount
    expect(() => complete([sell(1, 1)], tweak(total: 10, cash: 10)), throwsArgumentError);
    // zero or negative quantity
    expect(() => complete([sell(1, 0)], good), throwsArgumentError);
    expect(() => complete([sell(1, -1)], good), throwsArgumentError);
    expect(await db.select(db.invoices).get(), isEmpty);
    expect(await db.batchStock(b1), 150);
  });
}
