import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/fefo.dart';

void main() {
  final today = DateTime.utc(2026, 12, 12);
  BatchStock b(String id, DateTime exp, int qty) =>
      BatchStock(id: id, expiryDate: exp, availableBase: qty);

  test('takes from the earliest expiry first', () {
    final r = allocateFefo(
      batches: [
        b('late', DateTime.utc(2028, 1, 1), 50),
        b('early', DateTime.utc(2027, 1, 1), 50),
      ],
      requestedBase: 20,
      today: today,
    );
    expect(r.allocations, const [Allocation('early', 20)]);
    expect(r.isComplete, isTrue);
  });

  test('spans several batches', () {
    final r = allocateFefo(
      batches: [
        b('a', DateTime.utc(2027, 1, 1), 10),
        b('b', DateTime.utc(2027, 6, 1), 50),
      ],
      requestedBase: 30,
      today: today,
    );
    expect(r.allocations, const [Allocation('a', 10), Allocation('b', 20)]);
  });

  test('never sells expired batches; sells on the expiry day itself', () {
    final r = allocateFefo(
      batches: [
        b('expired', DateTime.utc(2026, 12, 11), 100),
        b('today', DateTime.utc(2026, 12, 12), 5),
      ],
      requestedBase: 10,
      today: today,
    );
    expect(r.allocations, const [Allocation('today', 5)]);
    expect(r.shortfallBase, 5);
    expect(r.isComplete, isFalse);
  });

  test('ignores empty batches and breaks ties by id', () {
    final r = allocateFefo(
      batches: [
        b('z', DateTime.utc(2027, 1, 1), 5),
        b('a', DateTime.utc(2027, 1, 1), 5),
        b('empty', DateTime.utc(2026, 12, 20), 0),
      ],
      requestedBase: 7,
      today: today,
    );
    expect(r.allocations, const [Allocation('a', 5), Allocation('z', 2)]);
  });

  test('time of day on dates is ignored', () {
    final r = allocateFefo(
      batches: [b('x', DateTime.utc(2026, 12, 12, 1), 3)],
      requestedBase: 3,
      today: DateTime.utc(2026, 12, 12, 23, 59),
    );
    expect(r.isComplete, isTrue);
  });

  test('request must be positive', () {
    expect(
      () => allocateFefo(batches: const [], requestedBase: 0, today: today),
      throwsArgumentError,
    );
  });
}
