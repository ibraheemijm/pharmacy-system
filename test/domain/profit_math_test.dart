import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/profit_math.dart';

void main() {
  test('first issue from a fresh batch', () {
    // cost 1000 for 100 pills -> 30 pills cost 300
    expect(
        costOfIssue(remainingCost: 1000, remainingQty: 100, quantityBase: 30),
        300);
  });

  test('rounds half up', () {
    // 1000/3 = 333.33 -> 333 ; 1000*2/3 = 666.67 -> 667
    expect(costOfIssue(remainingCost: 1000, remainingQty: 3, quantityBase: 1),
        333);
    expect(costOfIssue(remainingCost: 1000, remainingQty: 3, quantityBase: 2),
        667);
    // exactly .5 rounds up: 5 * 1 / 2 = 2.5 -> 3
    expect(costOfIssue(remainingCost: 5, remainingQty: 2, quantityBase: 1), 3);
  });

  test('issuing everything returns exactly the remaining cost (no drift)', () {
    var cost = 1000;
    var qty = 3;
    var total = 0;
    for (var i = 0; i < 3; i++) {
      final c = costOfIssue(
          remainingCost: cost, remainingQty: qty, quantityBase: 1);
      total += c;
      cost -= c;
      qty -= 1;
    }
    expect(total, 1000);
    expect(cost, 0);
  });

  test('invalid arguments', () {
    expect(
        () => costOfIssue(remainingCost: 10, remainingQty: 0, quantityBase: 1),
        throwsArgumentError);
    expect(
        () => costOfIssue(remainingCost: 10, remainingQty: 5, quantityBase: 6),
        throwsArgumentError);
    expect(
        () => costOfIssue(remainingCost: 10, remainingQty: 5, quantityBase: 0),
        throwsArgumentError);
  });

  test('profit summary with refunds, returns, write-offs, expenses', () {
    final p = computeProfit(
      sales: 10000,
      refunds: 500,
      costOfGoodsSold: 6000,
      returnedCost: 300,
      writeOffs: 400,
      expenses: 800,
    );
    expect(p.netSales, 9500);
    expect(p.netCostOfGoods, 5700);
    expect(p.grossProfit, 3800);
    expect(p.netProfit, 2600);
  });

  test('a loss is negative', () {
    final p = computeProfit(sales: 100, costOfGoodsSold: 80, expenses: 50);
    expect(p.netProfit, -30);
  });
}
