import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/report_repository.dart';

void main() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    // Hand-written rows: skip FK checks, we only test the arithmetic.
    await db.customStatement('PRAGMA foreign_keys = OFF');
  });
  tearDown(() => db.close());

  int at(DateTime d) => d.toUtc().millisecondsSinceEpoch ~/ 1000;

  Future<void> invoice(String id, DateTime when, int total, int due, int cost, {String status = 'completed'}) async {
    await db.customStatement(
        'INSERT INTO invoices (id, created_at, updated_at, invoice_number, shift_id, status, total, due_amount, issued_at) '
        "VALUES ('$id', ${at(when)}, ${at(when)}, 'N$id', 's', '$status', $total, $due, ${at(when)})");
    await db.customStatement(
        'INSERT INTO invoice_items (id, created_at, updated_at, invoice_id, product_id, batch_id, unit_name, unit_factor, '
        "quantity_units, quantity_base, unit_price, line_total, cost_amount) VALUES ('ii$id', ${at(when)}, ${at(when)}, '$id', 'p', 'b', 'علبة', 1, 1, 1, $total, $total, $cost)");
  }

  Future<void> pay(String id, DateTime when, String method, int amount) => db.customStatement(
      "INSERT INTO payments (id, created_at, method, amount) VALUES ('$id', ${at(when)}, '$method', $amount)");

  test('one day: sales, profit, cash, bank, credit; other days and voids excluded', () async {
    final today = DateTime.now();
    final noon = DateTime(today.year, today.month, today.day, 12);
    final yesterday = noon.subtract(const Duration(days: 1));

    await invoice('a', noon, 1000, 0, 600);
    await invoice('b', noon, 500, 200, 300); // 200 on credit
    await invoice('v', noon, 9999, 0, 1, status: 'void');
    await invoice('old', yesterday, 7777, 0, 1);
    await pay('p1', noon, 'cash', 1000);
    await pay('p2', noon, 'bank', 300);
    await pay('p3', noon, 'cash', -100); // cash refund
    await pay('p4', yesterday, 'cash', 5000);

    await db.customStatement(
        'INSERT INTO sales_return_items (id, created_at, return_id, invoice_item_id, batch_id, product_id, quantity_base, refund_amount, cost_amount) '
        "VALUES ('r1', ${at(noon)}, 'x', 'iia', 'b', 'p', 1, 100, 60)");
    await db.customStatement(
        'INSERT INTO expenses (id, created_at, updated_at, category, amount) '
        "VALUES ('e1', ${at(noon)}, ${at(noon)}, 'نظافة', 50)");
    await db.customStatement(
        'INSERT INTO stock_movements (id, created_at, batch_id, product_id, type, quantity_base, cost_amount) '
        "VALUES ('m1', ${at(noon)}, 'b', 'p', 'expiry_writeoff', -2, -40)");

    final s = await ReportRepository(db).day(today);
    expect(s.invoiceCount, 2);
    expect(s.sales, 1500);
    expect(s.refunds, 100);
    expect(s.profit.netSales, 1400);
    expect(s.profit.netCostOfGoods, 900 - 60);
    expect(s.profit.grossProfit, 1400 - 840);
    expect(s.profit.writeOffs, 40);
    expect(s.profit.expenses, 50);
    expect(s.profit.netProfit, 560 - 40 - 50);
    expect(s.cashIn, 1000);
    expect(s.cashOut, 100);
    expect(s.bankNet, 300);
    expect(s.creditGiven, 200);

    final y = await ReportRepository(db).day(yesterday);
    expect(y.sales, 7777);
    expect(y.cashIn, 5000);
  });

  test('an empty day is all zeros', () async {
    final s = await ReportRepository(db).day(DateTime(2020, 1, 1));
    expect(s.sales, 0);
    expect(s.profit.netProfit, 0);
  });
}
