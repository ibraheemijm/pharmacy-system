import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/reorder_math.dart';

void main() {
  test('not low -> nothing to order', () {
    expect(suggestedOrder(minStock: 10, stock: 11, sold: 100), 0);
    expect(suggestedOrder(minStock: 0, stock: 0, sold: 100), 0);
  });

  test('no sales: refill to twice the reorder level', () {
    expect(suggestedOrder(minStock: 10, stock: 3, sold: 0), 17);
  });

  test('strong demand: cover 30 days of sales', () {
    // 300 sold in 30 days = 10/day -> 300 target.
    expect(suggestedOrder(minStock: 10, stock: 5, sold: 300), 295);
  });

  test('at the level exactly counts as low', () {
    expect(suggestedOrder(minStock: 10, stock: 10, sold: 0), 10);
  });
}
