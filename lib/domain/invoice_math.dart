/// Invoice arithmetic. All amounts are integers in minor currency units (D-006).

class LineInput {
  const LineInput({
    required this.unitPrice,
    required this.quantityUnits,
    this.discount = 0,
  });

  final int unitPrice;
  final int quantityUnits;

  /// Fixed discount on this line (not per unit).
  final int discount;

  int get gross => unitPrice * quantityUnits;
  int get lineTotal => gross - discount;
}

class InvoiceTotals {
  const InvoiceTotals({
    required this.subtotal,
    required this.discountTotal,
    required this.total,
    required this.paid,
    required this.due,
    required this.change,
  });

  /// Sum of gross line amounts (before any discount).
  final int subtotal;

  /// Line discounts + invoice discount.
  final int discountTotal;
  final int total;
  final int paid;

  /// Unpaid remainder (آجل). A customer is required when this is > 0.
  final int due;

  /// Money to hand back when paid exceeds total.
  final int change;

  bool get requiresCustomer => due > 0;
}

/// Percentage discount using integer math, rounded half up.
/// `percentDiscount(1050, 10) == 105`, `percentDiscount(1005, 10) == 101`.
int percentDiscount(int amount, int percent) {
  if (amount < 0 || percent < 0 || percent > 100) {
    throw ArgumentError('invalid amount/percent');
  }
  return (amount * percent + 50) ~/ 100;
}

InvoiceTotals computeInvoice({
  required List<LineInput> lines,
  int invoiceDiscount = 0,
  List<int> payments = const [],
}) {
  if (lines.isEmpty) throw ArgumentError('invoice needs at least one line');
  if (invoiceDiscount < 0) {
    throw ArgumentError.value(invoiceDiscount, 'invoiceDiscount', 'negative');
  }
  var subtotal = 0;
  var lineDiscounts = 0;
  for (final l in lines) {
    if (l.unitPrice < 0 || l.quantityUnits <= 0 || l.discount < 0) {
      throw ArgumentError('invalid line');
    }
    if (l.discount > l.gross) {
      throw ArgumentError('line discount exceeds line amount');
    }
    subtotal += l.gross;
    lineDiscounts += l.discount;
  }
  if (invoiceDiscount > subtotal - lineDiscounts) {
    throw ArgumentError('invoice discount exceeds remaining amount');
  }
  final discountTotal = lineDiscounts + invoiceDiscount;
  final total = subtotal - discountTotal;
  var paid = 0;
  for (final p in payments) {
    if (p < 0) throw ArgumentError.value(p, 'payment', 'negative');
    paid += p;
  }
  return InvoiceTotals(
    subtotal: subtotal,
    discountTotal: discountTotal,
    total: total,
    paid: paid,
    due: paid >= total ? 0 : total - paid,
    change: paid > total ? paid - total : 0,
  );
}
