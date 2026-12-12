/// Pure unit-conversion rules (no Drift, no Flutter). See D-013.
///
/// A product's unit ladder is e.g. box=100, strip=10, pill=1 where the factor
/// is how many BASE units (the smallest, factor 1) one unit contains.
class UnitLevel {
  const UnitLevel(this.name, this.factor);

  final String name;
  final int factor;
}

class UnitQty {
  const UnitQty(this.name, this.quantity);

  final String name;
  final int quantity;

  @override
  bool operator ==(Object other) =>
      other is UnitQty && other.name == name && other.quantity == quantity;

  @override
  int get hashCode => Object.hash(name, quantity);

  @override
  String toString() => '$quantity $name';
}

/// Quantity in base units for [quantityUnits] of a unit with [factor].
int toBase(int quantityUnits, int factor) {
  if (factor <= 0) {
    throw ArgumentError.value(factor, 'factor', 'must be greater than 0');
  }
  return quantityUnits * factor;
}

/// Validates the ladder and returns it sorted from biggest to smallest unit.
/// The smallest unit must have factor 1 so any quantity can be expressed.
List<UnitLevel> _normalize(List<UnitLevel> ladder) {
  if (ladder.isEmpty) {
    throw ArgumentError.value(ladder, 'ladder', 'must not be empty');
  }
  for (final u in ladder) {
    if (u.factor <= 0) {
      throw ArgumentError.value(u.factor, 'factor', 'must be greater than 0');
    }
  }
  final sorted = [...ladder]..sort((a, b) => b.factor.compareTo(a.factor));
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i].factor == sorted[i - 1].factor) {
      throw ArgumentError('duplicate unit factor ${sorted[i].factor}');
    }
  }
  if (sorted.last.factor != 1) {
    throw ArgumentError('the smallest unit must have factor 1');
  }
  return sorted;
}

/// Splits a non-negative base quantity into units, biggest first, skipping
/// zero parts. 125 pills with box=100/strip=10/pill=1 -> 1 box, 2 strip, 5 pill.
List<UnitQty> splitIntoUnits(int baseQty, List<UnitLevel> ladder) {
  if (baseQty < 0) {
    throw ArgumentError.value(baseQty, 'baseQty', 'must not be negative');
  }
  final sorted = _normalize(ladder);
  var rest = baseQty;
  final out = <UnitQty>[];
  for (final u in sorted) {
    final q = rest ~/ u.factor;
    if (q > 0) {
      out.add(UnitQty(u.name, q));
      rest -= q * u.factor;
    }
  }
  return out;
}

/// Human readable stock, e.g. `1 علبة + 2 شريط + 5 حبة`. Zero is shown in the
/// smallest unit. Negative quantities (shortage) get a leading minus.
String formatStock(int baseQty, List<UnitLevel> ladder) {
  final sorted = _normalize(ladder);
  if (baseQty == 0) return '0 ${sorted.last.name}';
  final parts = splitIntoUnits(baseQty.abs(), ladder).join(' + ');
  return baseQty < 0 ? '-$parts' : parts;
}
