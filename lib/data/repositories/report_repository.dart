import 'package:drift/drift.dart';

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

  Future<DaySummary> day(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final from = _secs(start);
    final to = _secs(DateTime(day.year, day.month, day.day + 1));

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
}
