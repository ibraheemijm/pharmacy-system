// Cost of goods and real profit. Pure functions; minor units (D-006, D-016).

/// Cost of issuing [quantityBase] units out of a batch, computed from what is
/// LEFT in the batch ([remainingCost] / [remainingQty], i.e. the sums in
/// `v_batch_stock`). Rounded half up. Issuing everything that is left returns
/// exactly [remainingCost], so rounding can never leak or invent money over
/// the life of a batch (D-018).
int costOfIssue({
  required int remainingCost,
  required int remainingQty,
  required int quantityBase,
}) {
  if (remainingQty <= 0) {
    throw ArgumentError.value(remainingQty, 'remainingQty', 'must be > 0');
  }
  if (quantityBase <= 0 || quantityBase > remainingQty) {
    throw ArgumentError.value(
        quantityBase, 'quantityBase', 'must be between 1 and remainingQty');
  }
  if (quantityBase == remainingQty) return remainingCost;
  return (remainingCost * quantityBase * 2 + remainingQty) ~/ (2 * remainingQty);
}

class ProfitSummary {
  const ProfitSummary({
    required this.netSales,
    required this.netCostOfGoods,
    required this.grossProfit,
    required this.writeOffs,
    required this.expenses,
    required this.netProfit,
  });

  /// Sales minus customer refunds.
  final int netSales;

  /// Cost of goods sold minus cost of goods that came back.
  final int netCostOfGoods;
  final int grossProfit;

  /// Cost of expired/damaged stock written off (a loss).
  final int writeOffs;
  final int expenses;
  final int netProfit;
}

ProfitSummary computeProfit({
  required int sales,
  int refunds = 0,
  required int costOfGoodsSold,
  int returnedCost = 0,
  int writeOffs = 0,
  int expenses = 0,
}) {
  for (final v in [sales, refunds, costOfGoodsSold, returnedCost, writeOffs, expenses]) {
    if (v < 0) throw ArgumentError.value(v, 'amount', 'must not be negative');
  }
  final netSales = sales - refunds;
  final netCost = costOfGoodsSold - returnedCost;
  final gross = netSales - netCost;
  return ProfitSummary(
    netSales: netSales,
    netCostOfGoods: netCost,
    grossProfit: gross,
    writeOffs: writeOffs,
    expenses: expenses,
    netProfit: gross - writeOffs - expenses,
  );
}
