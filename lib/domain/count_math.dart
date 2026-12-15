// Value of a stock-count difference. Pure; whole pounds (D-021, D-016).

import 'profit_math.dart';

/// Signed cost of correcting a batch by [delta] base units (counted - expected).
///
/// - Shortage (delta < 0): cost of issuing from what is left in the batch,
///   via [costOfIssue], returned negative. Never exceeds the remaining stock.
/// - Surplus (delta > 0): valued at the batch's current unit cost, or at its
///   original unit cost when nothing is left in it. Rounded half up.
int countDeltaCost({
  required int delta,
  required int remainingQty,
  required int remainingCost,
  required int batchCostTotal,
  required int batchQtyReceived,
}) {
  if (delta == 0) return 0;
  if (delta < 0) {
    final q = -delta;
    if (remainingQty > 0) {
      return -costOfIssue(
        remainingCost: remainingCost,
        remainingQty: remainingQty,
        quantityBase: q > remainingQty ? remainingQty : q,
      );
    }
    return -_prorata(batchCostTotal, batchQtyReceived, q);
  }
  return remainingQty > 0
      ? _prorata(remainingCost, remainingQty, delta)
      : _prorata(batchCostTotal, batchQtyReceived, delta);
}

int _prorata(int cost, int qty, int n) {
  if (qty <= 0) return 0;
  return (cost * n * 2 + qty) ~/ (2 * qty);
}
