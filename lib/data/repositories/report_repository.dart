import 'package:drift/drift.dart';

import '../../domain/expiry_radar.dart';
import '../../domain/profit_math.dart';
import '../db/app_database.dart';

/// Figures for one local calendar day (P8-02). All money in whole pounds.
class DaySummary {
  const DaySummary({
    required this.invoiceCount,
    required this.sales,
    required this.refunds,
    required this.cashIn,
    required this.cashOut,
    required this.bankNet,
    required this.creditGiven,
    required this.profit,
  });

  final int invoiceCount;
  final int sales;
  final int refunds;
  final int cashIn;
  final int cashOut;

  /// Bank transfers received minus refunded.
  final int bankNet;

  /// Sold on credit today (customers now owe this).
  final int creditGiven;
  final ProfitSummary profit;
}

/// A batch with stock that expires within the next 90 days.
class ExpiringBatch {
  const ExpiringBatch({
    required this.productName,
    required this.batchNumber,
    required this.expiry,
    required this.daysLeft,
    required this.bucket,
    required this.qty,
    required this.cost,
  });

  final String productName;
  final String batchNumber;
  final DateTime expiry;
  final int daysLeft;
  final ExpiryBucket bucket;
  final int qty;
  final int cost;
}

/// A closed shift as shown in the audit list (P8-04).
class ShiftAudit {
  const ShiftAudit({
    required this.id,
    required this.cashier,
    required this.openedAt,
    required this.closedAt,
    required this.expected,
    required this.counted,
    required this.difference,
  });

  final String id;
  final String cashier;
  final DateTime openedAt;
  final DateTime? closedAt;
  final int expected;
  final int counted;

  /// counted - expected: negative = shortage.
  final int difference;
}

class ProductSales {
  const ProductSales(this.name, this.qtyBase, this.revenue);

  final String name;

  /// Units sold net of nothing (gross, base units) and revenue in pounds.
  final int qtyBase;
  final int revenue;
}

class DeadProduct {
  const DeadProduct(this.name, this.qty, this.cost, this.lastSold);

  final String name;
  final int qty;
  final int cost;

  /// Null = never sold.
  final DateTime? lastSold;
}

class PartyBalance {
  const PartyBalance(this.name, this.amount);

  final String name;
  final int amount;
}

/// Money owed to us / by us, and what the shelves are worth (P8-05).
class Balances {
  const Balances({
    required this.customerDebt,
    required this.supplierDebt,
    required this.stockValue,
    required this.topDebtors,
    required this.topSuppliers,
  });

  final int customerDebt;
  final int supplierDebt;

  /// Remaining stock at batch cost, expired batches included (it is still
  /// money sitting on the shelf until written off).
  final int stockValue;
  final List<PartyBalance> topDebtors;
  final List<PartyBalance> topSuppliers;
}

class ReportRepository {
  ReportRepository(this._db);

  final AppDatabase _db;

  static int _secs(DateTime d) => d.toUtc().millisecondsSinceEpoch ~/ 1000;

  Future<int> _sum(String sql, int from, int to) async {
    final r = await _db.customSelect(
      sql,
      variables: [Variable.withInt(from), Variable.withInt(to)],
    ).getSingle();
    return r.read<int>('v');
  }

  Future<DaySummary> day(DateTime day) => range(day, day);

  /// Same figures over the local days [first]..[last] inclusive.
  Future<DaySummary> range(DateTime first, DateTime last) async {
    final from = _secs(DateTime(first.year, first.month, first.day));
    final to = _secs(DateTime(last.year, last.month, last.day + 1));

    const when = "i.status = 'completed' AND i.deleted_at IS NULL "
        'AND COALESCE(i.issued_at, i.created_at) >= ? AND COALESCE(i.issued_at, i.created_at) < ?';

    final inv = await _db.customSelect(
      'SELECT COUNT(*) AS c, COALESCE(SUM(i.total),0) AS t, COALESCE(SUM(i.due_amount),0) AS d '
      'FROM invoices i WHERE $when',
      variables: [Variable.withInt(from), Variable.withInt(to)],
    ).getSingle();
    final cogs = await _sum(
      'SELECT COALESCE(SUM(ii.cost_amount),0) AS v FROM invoice_items ii '
      'JOIN invoices i ON i.id = ii.invoice_id WHERE ii.deleted_at IS NULL AND $when',
      from,
      to,
    );
    final refunds = await _sum(
      'SELECT COALESCE(SUM(refund_amount),0) AS v FROM sales_return_items '
      'WHERE created_at >= ? AND created_at < ?',
      from,
      to,
    );
    final returnedCost = await _sum(
      'SELECT COALESCE(SUM(cost_amount),0) AS v FROM sales_return_items '
      'WHERE created_at >= ? AND created_at < ?',
      from,
      to,
    );
    final writeOffs = await _sum(
      'SELECT COALESCE(-SUM(cost_amount),0) AS v FROM stock_movements '
      "WHERE type IN ('expiry_writeoff','damage') AND created_at >= ? AND created_at < ?",
      from,
      to,
    );
    final expenses = await _sum(
      'SELECT COALESCE(SUM(amount),0) AS v FROM expenses '
      'WHERE deleted_at IS NULL AND created_at >= ? AND created_at < ?',
      from,
      to,
    );
    final pay = await _db.customSelect(
      '''
SELECT
  COALESCE(SUM(CASE WHEN method = 'cash' AND amount > 0 THEN amount END), 0) AS cash_in,
  COALESCE(SUM(CASE WHEN method = 'cash' AND amount < 0 THEN -amount END), 0) AS cash_out,
  COALESCE(SUM(CASE WHEN method = 'bank' THEN amount END), 0) AS bank_net
FROM payments WHERE created_at >= ? AND created_at < ?
''',
      variables: [Variable.withInt(from), Variable.withInt(to)],
    ).getSingle();

    final sales = inv.read<int>('t');
    return DaySummary(
      invoiceCount: inv.read<int>('c'),
      sales: sales,
      refunds: refunds,
      cashIn: pay.read<int>('cash_in'),
      cashOut: pay.read<int>('cash_out'),
      bankNet: pay.read<int>('bank_net'),
      creditGiven: inv.read<int>('d'),
      profit: computeProfit(
        sales: sales,
        refunds: refunds,
        costOfGoodsSold: cogs,
        returnedCost: returnedCost,
        writeOffs: writeOffs,
        expenses: expenses,
      ),
    );
  }

  /// Batches with stock expiring from today through the next 90 days, soonest
  /// first (already-expired stock is handled by the write-off screen).
  Future<List<ExpiringBatch>> expiring({DateTime? today}) async {
    final t = today ?? DateTime.now();
    final from = DateTime.utc(t.year, t.month, t.day);
    final to = from.add(const Duration(days: 90));
    final rows = await _db.customSelect(
      '''
SELECT s.qty AS qty, s.cost AS cost, p.name AS pname,
       b.batch_number AS bnum, b.expiry_date AS expiry
FROM v_batch_stock s
JOIN batches b ON b.id = s.batch_id AND b.deleted_at IS NULL
JOIN products p ON p.id = s.product_id
WHERE s.qty > 0 AND b.expiry_date >= ? AND b.expiry_date <= ?
ORDER BY b.expiry_date, p.name
''',
      variables: [Variable.withDateTime(from), Variable.withDateTime(to)],
    ).get();
    return [
      for (final r in rows)
        ExpiringBatch(
          productName: r.read<String>('pname'),
          batchNumber: r.read<String>('bnum'),
          expiry: r.read<DateTime>('expiry').toUtc(),
          daysLeft: daysUntilExpiry(r.read<DateTime>('expiry').toUtc(), t),
          bucket: expiryBucket(r.read<DateTime>('expiry').toUtc(), t),
          qty: r.read<int>('qty'),
          cost: r.read<int>('cost'),
        ),
    ];
  }

  /// Closed shifts that were closed within the local days [first]..[last]
  /// (inclusive), newest first.
  Future<List<ShiftAudit>> shifts(DateTime first, DateTime last) async {
    final from = _secs(DateTime(first.year, first.month, first.day));
    final to = _secs(DateTime(last.year, last.month, last.day + 1));
    final rows = await _db.customSelect(
      '''
SELECT s.id AS id, u.display_name AS cashier, s.opened_at AS opened, s.closed_at AS closed,
       s.expected_cash AS expected, s.counted_cash AS counted, s.difference AS diff
FROM shifts s JOIN users u ON u.id = s.user_id
WHERE s.status = 'closed' AND s.deleted_at IS NULL AND s.closed_at >= ? AND s.closed_at < ?
ORDER BY s.closed_at DESC
''',
      variables: [Variable.withInt(from), Variable.withInt(to)],
    ).get();
    return [
      for (final r in rows)
        ShiftAudit(
          id: r.read<String>('id'),
          cashier: r.read<String>('cashier'),
          openedAt: r.read<DateTime>('opened').toLocal(),
          closedAt: r.read<DateTime?>('closed')?.toLocal(),
          expected: r.read<int?>('expected') ?? 0,
          counted: r.read<int?>('counted') ?? 0,
          difference: r.read<int?>('diff') ?? 0,
        ),
    ];
  }

  Future<Balances> balances() async {
    Future<int> one(String sql) async =>
        (await _db.customSelect(sql).getSingle()).read<int>('v');
    Future<List<PartyBalance>> top(String sql) async => [
          for (final r in await _db.customSelect(sql).get())
            PartyBalance(r.read<String>('n'), r.read<int>('b')),
        ];
    return Balances(
      customerDebt: await one('SELECT COALESCE(SUM(balance),0) AS v FROM v_customer_balance WHERE balance > 0'),
      supplierDebt: await one('SELECT COALESCE(SUM(balance),0) AS v FROM v_supplier_balance WHERE balance > 0'),
      stockValue: await one('SELECT COALESCE(SUM(cost),0) AS v FROM v_batch_stock WHERE qty > 0'),
      topDebtors: await top(
          'SELECT c.name AS n, v.balance AS b FROM v_customer_balance v JOIN customers c ON c.id = v.customer_id '
          'WHERE v.balance > 0 AND c.deleted_at IS NULL ORDER BY v.balance DESC, c.name LIMIT 5'),
      topSuppliers: await top(
          'SELECT c.name AS n, v.balance AS b FROM v_supplier_balance v JOIN suppliers c ON c.id = v.supplier_id '
          'WHERE v.balance > 0 AND c.deleted_at IS NULL ORDER BY v.balance DESC, c.name LIMIT 5'),
    );
  }

  /// Best sellers by revenue over the local days [first]..[last].
  Future<List<ProductSales>> topProducts(DateTime first, DateTime last, {int limit = 10}) async {
    final from = _secs(DateTime(first.year, first.month, first.day));
    final to = _secs(DateTime(last.year, last.month, last.day + 1));
    final rows = await _db.customSelect(
      '''
SELECT p.name AS n, SUM(ii.quantity_base) AS q, SUM(ii.line_total) AS r
FROM invoice_items ii
JOIN invoices i ON i.id = ii.invoice_id
JOIN products p ON p.id = ii.product_id
WHERE i.status = 'completed' AND i.deleted_at IS NULL AND ii.deleted_at IS NULL
  AND COALESCE(i.issued_at, i.created_at) >= ? AND COALESCE(i.issued_at, i.created_at) < ?
GROUP BY ii.product_id ORDER BY r DESC, n LIMIT ?
''',
      variables: [Variable.withInt(from), Variable.withInt(to), Variable.withInt(limit)],
    ).get();
    return [for (final r in rows) ProductSales(r.read<String>('n'), r.read<int>('q'), r.read<int>('r'))];
  }

  /// Products with stock that have not sold for [days] days (or never), the
  /// most money tied up first.
  Future<List<DeadProduct>> deadStock({int days = 60, DateTime? today, int limit = 15}) async {
    final t = today ?? DateTime.now();
    final cutoff = _secs(DateTime(t.year, t.month, t.day - days));
    final rows = await _db.customSelect(
      '''
SELECT p.name AS n, SUM(s.qty) AS q, SUM(s.cost) AS c,
  (SELECT MAX(COALESCE(i.issued_at, i.created_at)) FROM invoice_items ii
     JOIN invoices i ON i.id = ii.invoice_id
    WHERE ii.product_id = p.id AND i.status = 'completed' AND i.deleted_at IS NULL) AS last_sold
FROM v_batch_stock s JOIN products p ON p.id = s.product_id
WHERE s.qty > 0 AND p.deleted_at IS NULL
GROUP BY p.id
HAVING last_sold IS NULL OR last_sold < ?
ORDER BY c DESC, n LIMIT ?
''',
      variables: [Variable.withInt(cutoff), Variable.withInt(limit)],
    ).get();
    return [
      for (final r in rows)
        DeadProduct(r.read<String>('n'), r.read<int>('q'), r.read<int>('c'),
            r.read<DateTime?>('last_sold')?.toLocal()),
    ];
  }
}
