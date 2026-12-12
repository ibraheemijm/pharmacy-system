// Shift (drawer) reconciliation. Pure function; amounts in minor units (D-006).

enum ShiftOutcome { balanced, shortage, surplus }

class ShiftSummary {
  const ShiftSummary({
    required this.expectedCash,
    this.countedCash,
    this.difference,
    this.outcome,
  });

  /// What the drawer should hold according to the system.
  final int expectedCash;

  /// What the cashier actually counted (null until the shift is closed).
  final int? countedCash;

  /// counted - expected: negative = shortage, positive = surplus.
  final int? difference;
  final ShiftOutcome? outcome;
}

/// expected = opening + cashReceived - cashRefunded - expenses.
///
/// - [cashReceived]: cash payments on sales plus cash collected on old debts.
/// - Bank transfers are NOT part of the drawer; report them separately.
ShiftSummary reconcileShift({
  required int openingCash,
  required int cashReceived,
  int cashRefunded = 0,
  int expenses = 0,
  int? countedCash,
}) {
  for (final v in [openingCash, cashReceived, cashRefunded, expenses]) {
    if (v < 0) throw ArgumentError.value(v, 'amount', 'must not be negative');
  }
  final expected = openingCash + cashReceived - cashRefunded - expenses;
  if (countedCash == null) return ShiftSummary(expectedCash: expected);
  if (countedCash < 0) {
    throw ArgumentError.value(countedCash, 'countedCash', 'negative');
  }
  final diff = countedCash - expected;
  return ShiftSummary(
    expectedCash: expected,
    countedCash: countedCash,
    difference: diff,
    outcome: diff == 0
        ? ShiftOutcome.balanced
        : diff < 0
            ? ShiftOutcome.shortage
            : ShiftOutcome.surplus,
  );
}
