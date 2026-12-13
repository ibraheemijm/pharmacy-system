import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/money.dart';

void main() {
  test('normalizeDigits converts Arabic-Indic and Persian digits', () {
    expect(normalizeDigits('٤٨٢١'), '4821');
    expect(normalizeDigits('۱۲۳'), '123');
    expect(normalizeDigits('a٣b7'), 'a3b7');
    expect(normalizeDigits('1234'), '1234');
  });

  test('parseAmount accepts whole numbers in any digit style', () {
    expect(parseAmount('1500'), 1500);
    expect(parseAmount('1,500'), 1500);
    expect(parseAmount('١٬٥٠٠'), 1500);
    expect(parseAmount('١،٥٠٠'), 1500);
    expect(parseAmount(' 20 '), 20);
    expect(parseAmount('0'), 0);
  });

  test('parseAmount rejects bad input', () {
    expect(parseAmount(''), isNull);
    expect(parseAmount('   '), isNull);
    expect(parseAmount('abc'), isNull);
    expect(parseAmount('12.5'), isNull);
    expect(parseAmount('-5'), isNull);
    expect(parseAmount('1234567890123'), isNull);
  });

  test('formatAmount groups thousands', () {
    expect(formatAmount(0), '0');
    expect(formatAmount(999), '999');
    expect(formatAmount(1000), '1,000');
    expect(formatAmount(1234567), '1,234,567');
    expect(formatAmount(-1234), '-1,234');
    expect(formatAmount(-50), '-50');
  });
}
