import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/count_math.dart';

void main() {
  int cost(int delta, {int q = 200, int c = 1000}) => countDeltaCost(
        delta: delta,
        remainingQty: q,
        remainingCost: c,
        batchCostTotal: 1000,
        batchQtyReceived: 200,
      );

  test('zero difference costs nothing', () => expect(cost(0), 0));

  test('shortage is negative and pro-rata of what is left', () {
    expect(cost(-10), -50);
    expect(cost(-200), -1000); // everything: exact remaining cost
  });

  test('shortage never exceeds the remaining stock', () {
    expect(cost(-500, q: 20, c: 100), -100);
  });

  test('surplus is valued at the current unit cost', () {
    expect(cost(10), 50);
    expect(cost(10, q: 100, c: 1000), 100);
  });

  test('empty batch falls back to its original unit cost', () {
    expect(cost(10, q: 0, c: 0), 50);
    expect(cost(-10, q: 0, c: 0), -50);
  });

  test('rounds half up', () {
    expect(countDeltaCost(
      delta: 1, remainingQty: 4, remainingCost: 10,
      batchCostTotal: 10, batchQtyReceived: 4,
    ), 3); // 2.5 -> 3
  });
}
