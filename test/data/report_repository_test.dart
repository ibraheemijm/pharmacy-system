import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/report_repository.dart';

void main() {
  group('period', _periodTests);
  group('balances', _balanceTests);
  group('shifts', _shiftTests);
  group('expiring', _expiringTests);
  group('day', _dayTests);
}

void _dayTests() {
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

void _expiringTests() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement('PRAGMA foreign_keys = OFF');
  });
  tearDown(() => db.close());

  int day(DateTime d, int plus) =>
      DateTime.utc(d.year, d.month, d.day).add(Duration(days: plus)).millisecondsSinceEpoch ~/ 1000;

  test('expiring lists stocked batches within 90 days, bucketed, excludes expired/empty/far', () async {
    final now = DateTime.now();
    await db.customStatement("INSERT INTO products (id, created_at, updated_at, name) VALUES ('p','0','0','Panadol')");
    Future<void> batch(String id, int plus, int qty, int cost) async {
      await db.customStatement(
          'INSERT INTO batches (id, created_at, updated_at, product_id, batch_number, expiry_date, cost_total, qty_received_base) '
          "VALUES ('$id', 0, 0, 'p', '$id', ${day(now, plus)}, $cost, ${qty == 0 ? 1 : qty})");
      if (qty > 0) {
        await db.customStatement(
            'INSERT INTO stock_movements (id, created_at, batch_id, product_id, type, quantity_base, cost_amount) '
            "VALUES ('m$id', 0, '$id', 'p', 'purchase', $qty, $cost)");
      }
    }

    await batch('today', 0, 5, 50);
    await batch('d20', 20, 10, 100);
    await batch('d45', 45, 1, 10);
    await batch('d90', 90, 2, 20);
    await batch('d91', 91, 3, 30);
    await batch('gone', -1, 4, 40);
    await batch('empty', 10, 0, 0);

    final list = await ReportRepository(db).expiring(today: now);
    expect(list.map((e) => e.batchNumber), ['today', 'd20', 'd45', 'd90']);
    expect(list.map((e) => e.bucket.name), ['within30', 'within30', 'within60', 'within90']);
    expect(list.first.daysLeft, 0);
    expect(list.first.cost, 50);
  });
}

void _shiftTests() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement('PRAGMA foreign_keys = OFF');
  });
  tearDown(() => db.close());

  test('closed shifts of one day with their differences; open or other days excluded', () async {
    final today = DateTime.now();
    int at(DateTime d) => d.toUtc().millisecondsSinceEpoch ~/ 1000;
    final noon = DateTime(today.year, today.month, today.day, 12);
    final yday = noon.subtract(const Duration(days: 1));
    await db.customStatement("INSERT INTO users (id, created_at, updated_at, username, display_name, pin_hash, pin_salt, role_id) VALUES ('u', 0, 0, 'a', 'أحمد', 'h', 's', 'r')");
    Future<void> shift(String id, DateTime closed, String status, int exp, int cnt) => db.customStatement(
        'INSERT INTO shifts (id, created_at, updated_at, user_id, opened_at, closed_at, expected_cash, counted_cash, difference, status) '
        "VALUES ('$id', 0, 0, 'u', ${at(closed.subtract(const Duration(hours: 8)))}, ${at(closed)}, $exp, $cnt, ${cnt - exp}, '$status')");
    await shift('short', noon, 'closed', 1000, 900);
    await shift('over', noon.subtract(const Duration(hours: 1)), 'closed', 500, 520);
    await shift('ok', noon.subtract(const Duration(hours: 2)), 'closed', 300, 300);
    await shift('open', noon, 'open', 0, 0);
    await shift('old', yday, 'closed', 100, 0);

    final list = await ReportRepository(db).shifts(today, today);
    expect(list.map((s) => s.id), ['short', 'over', 'ok']);
    expect(list.first.cashier, 'أحمد');
    expect(list.map((s) => s.difference), [-100, 20, 0]);
  });
}

void _balanceTests() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement('PRAGMA foreign_keys = OFF');
  });
  tearDown(() => db.close());

  test('debts, supplier dues and stock value; settled and zero rows ignored', () async {
    Future<void> cust(String id, String name) => db.customStatement(
        "INSERT INTO customers (id, created_at, updated_at, name) VALUES ('$id', 0, 0, '$name')");
    Future<void> sup(String id, String name) => db.customStatement(
        "INSERT INTO suppliers (id, created_at, updated_at, name) VALUES ('$id', 0, 0, '$name')");
    Future<void> cl(String id, String cust, int amt) => db.customStatement(
        "INSERT INTO customer_ledger (id, created_at, customer_id, type, amount) VALUES ('$id', 0, '$cust', 'invoice', $amt)");
    Future<void> sl(String id, String sup, int amt) => db.customStatement(
        "INSERT INTO supplier_ledger (id, created_at, supplier_id, type, amount) VALUES ('$id', 0, '$sup', 'invoice', $amt)");

    await cust('c1', 'علي');
    await cust('c2', 'سارة');
    await cust('c3', 'مسدَّد');
    await cl('l1', 'c1', 500);
    await cl('l2', 'c1', -100); // payment
    await cl('l3', 'c2', 900);
    await cl('l4', 'c3', 50);
    await cl('l5', 'c3', -50);
    await sup('s1', 'الشركة');
    await sl('m1', 's1', 2000);
    await sl('m2', 's1', -500);

    await db.customStatement(
        'INSERT INTO stock_movements (id, created_at, batch_id, product_id, type, quantity_base, cost_amount) '
        "VALUES ('a', 0, 'b1', 'p', 'purchase', 10, 300), ('b', 0, 'b1', 'p', 'sale', -4, -120), "
        "('c', 0, 'b2', 'p', 'purchase', 5, 100), ('d', 0, 'b2', 'p', 'sale', -5, -100)");

    final b = await ReportRepository(db).balances();
    expect(b.customerDebt, 400 + 900);
    expect(b.supplierDebt, 1500);
    expect(b.stockValue, 180); // b1 only; b2 is empty
    expect(b.topDebtors.map((e) => e.name), ['سارة', 'علي']);
    expect(b.topDebtors.first.amount, 900);
    expect(b.topSuppliers.single.amount, 1500);
  });
}

void _periodTests() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement('PRAGMA foreign_keys = OFF');
  });
  tearDown(() => db.close());

  int at(DateTime d) => d.toUtc().millisecondsSinceEpoch ~/ 1000;

  test('range sums days; best sellers ranked by revenue; dead stock = stocked but unsold', () async {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day, 12);
    DateTime ago(int d) => DateTime(n.year, n.month, n.day - d, 12);
    for (final p in ['pa', 'pb', 'pc', 'pd']) {
      await db.customStatement("INSERT INTO products (id, created_at, updated_at, name) VALUES ('$p', 0, 0, 'name-$p')");
    }
    Future<void> sale(String id, DateTime when, String product, int qty, int total, int cost) async {
      await db.customStatement(
          'INSERT INTO invoices (id, created_at, updated_at, invoice_number, shift_id, status, total, issued_at) '
          "VALUES ('$id', ${at(when)}, ${at(when)}, 'N$id', 's', 'completed', $total, ${at(when)})");
      await db.customStatement(
          'INSERT INTO invoice_items (id, created_at, updated_at, invoice_id, product_id, batch_id, unit_name, unit_factor, '
          "quantity_units, quantity_base, unit_price, line_total, cost_amount) VALUES ('i$id', 0, 0, '$id', '$product', 'b', 'x', 1, $qty, $qty, 1, $total, $cost)");
    }

    await sale('s1', today, 'pa', 2, 300, 100);
    await sale('s2', ago(3), 'pb', 10, 500, 200);
    await sale('s3', ago(3), 'pa', 1, 150, 50);
    await sale('s4', ago(20), 'pc', 1, 9000, 1000); // outside 7 days

    final repo = ReportRepository(db);
    final week = await repo.range(ago(6), today);
    expect(week.sales, 950);
    expect(week.profit.grossProfit, 950 - 350);
    final one = await repo.day(today);
    expect(one.sales, 300);

    final top = await repo.topProducts(ago(6), today);
    expect(top.map((e) => e.name), ['name-pb', 'name-pa']);
    expect(top.last.revenue, 450);
    expect(top.last.qtyBase, 3);

    // stock: pa sold recently, pc sold 20 days ago, pb recent, pd never sold
    for (final p in ['pa', 'pb', 'pc', 'pd']) {
      await db.customStatement(
          'INSERT INTO stock_movements (id, created_at, batch_id, product_id, type, quantity_base, cost_amount) '
          "VALUES ('m$p', 0, 'b$p', '$p', 'purchase', 5, ${p == 'pd' ? 700 : 100})");
    }
    final dead = await repo.deadStock(days: 10, today: n);
    expect(dead.map((e) => e.name), ['name-pd', 'name-pc']);
    expect(dead.first.lastSold, isNull);
    expect(dead.last.cost, 100);
  });
}
