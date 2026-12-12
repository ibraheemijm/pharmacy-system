/// FEFO (first expired, first out) batch allocation (D-009). Pure function.

class BatchStock {
  const BatchStock({
    required this.id,
    required this.expiryDate,
    required this.availableBase,
  });

  final String id;
  final DateTime expiryDate;

  /// Current stock of this batch in base units (from stock movements).
  final int availableBase;
}

class Allocation {
  const Allocation(this.batchId, this.quantityBase);

  final String batchId;
  final int quantityBase;

  @override
  bool operator ==(Object other) =>
      other is Allocation &&
      other.batchId == batchId &&
      other.quantityBase == quantityBase;

  @override
  int get hashCode => Object.hash(batchId, quantityBase);

  @override
  String toString() => '$batchId:$quantityBase';
}

class FefoResult {
  const FefoResult(this.allocations, this.shortfallBase);

  final List<Allocation> allocations;

  /// Part of the request that could not be covered by sellable stock.
  final int shortfallBase;

  bool get isComplete => shortfallBase == 0;
}

DateTime _dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Allocates [requestedBase] across [batches], earliest expiry first.
///
/// Rules:
/// - A batch is sellable through its expiry date (inclusive); a batch whose
///   expiry date is before [today] is never sold.
/// - Batches with no stock are ignored.
/// - Ties on expiry date are broken by batch id so the result is deterministic.
FefoResult allocateFefo({
  required List<BatchStock> batches,
  required int requestedBase,
  required DateTime today,
}) {
  if (requestedBase <= 0) {
    throw ArgumentError.value(requestedBase, 'requestedBase', 'must be > 0');
  }
  final cutoff = _dateOnly(today);
  final sellable = batches
      .where((b) =>
          b.availableBase > 0 && !_dateOnly(b.expiryDate).isBefore(cutoff))
      .toList()
    ..sort((a, b) {
      final byDate = _dateOnly(a.expiryDate).compareTo(_dateOnly(b.expiryDate));
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });

  var remaining = requestedBase;
  final out = <Allocation>[];
  for (final b in sellable) {
    if (remaining == 0) break;
    final take = b.availableBase < remaining ? b.availableBase : remaining;
    out.add(Allocation(b.id, take));
    remaining -= take;
  }
  return FefoResult(out, remaining);
}
