import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/units.dart';

void main() {
  const ladder = [
    UnitLevel('علبة', 100),
    UnitLevel('شريط', 10),
    UnitLevel('حبة', 1),
  ];

  test('toBase multiplies by factor', () {
    expect(toBase(3, 10), 30);
    expect(() => toBase(1, 0), throwsArgumentError);
  });

  test('splits 125 pills into box, strips, pills', () {
    expect(splitIntoUnits(125, ladder), const [
      UnitQty('علبة', 1),
      UnitQty('شريط', 2),
      UnitQty('حبة', 5),
    ]);
  });

  test('ladder order does not matter', () {
    expect(splitIntoUnits(30, ladder.reversed.toList()),
        const [UnitQty('شريط', 3)]);
  });

  test('formatStock', () {
    expect(formatStock(125, ladder), '1 علبة + 2 شريط + 5 حبة');
    expect(formatStock(200, ladder), '2 علبة');
    expect(formatStock(0, ladder), '0 حبة');
    expect(formatStock(-15, ladder), '-1 شريط + 5 حبة');
  });

  test('ladder must end at factor 1 and have unique positive factors', () {
    expect(() => splitIntoUnits(5, const [UnitLevel('علبة', 10)]),
        throwsArgumentError);
    expect(
        () => splitIntoUnits(
            5, const [UnitLevel('a', 1), UnitLevel('b', 1)]),
        throwsArgumentError);
    expect(() => splitIntoUnits(5, const []), throwsArgumentError);
    expect(() => splitIntoUnits(-1, ladder), throwsArgumentError);
  });
}
