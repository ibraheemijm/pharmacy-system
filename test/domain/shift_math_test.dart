import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/shift_math.dart';

void main() {
  test('expected cash and balanced shift', () {
    final s = reconcileShift(
      openingCash: 5000,
      cashReceived: 12000,
      cashRefunded: 500,
      expenses: 1500,
      countedCash: 15000,
    );
    expect(s.expectedCash, 15000);
    expect(s.difference, 0);
    expect(s.outcome, ShiftOutcome.balanced);
  });

  test('shortage and surplus', () {
    final short = reconcileShift(
        openingCash: 1000, cashReceived: 1000, countedCash: 1900);
    expect(short.difference, -100);
    expect(short.outcome, ShiftOutcome.shortage);
    final over = reconcileShift(
        openingCash: 1000, cashReceived: 1000, countedCash: 2050);
    expect(over.difference, 50);
    expect(over.outcome, ShiftOutcome.surplus);
  });

  test('before closing only expected is known', () {
    final s = reconcileShift(openingCash: 100, cashReceived: 50);
    expect(s.expectedCash, 150);
    expect(s.countedCash, isNull);
    expect(s.outcome, isNull);
  });

  test('negative inputs rejected', () {
    expect(() => reconcileShift(openingCash: -1, cashReceived: 0),
        throwsArgumentError);
    expect(
        () => reconcileShift(openingCash: 0, cashReceived: 0, countedCash: -1),
        throwsArgumentError);
  });
}
