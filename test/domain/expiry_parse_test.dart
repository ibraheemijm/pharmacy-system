import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/expiry_parse.dart';

void main() {
  test('full dates in both orders', () {
    expect(parseExpiry('2027-12-31'), DateTime.utc(2027, 12, 31));
    expect(parseExpiry('31/12/2027'), DateTime.utc(2027, 12, 31));
    expect(parseExpiry('2027/1/5'), DateTime.utc(2027, 1, 5));
  });

  test('month/year means the last day of the month', () {
    expect(parseExpiry('12/2027'), DateTime.utc(2027, 12, 31));
    expect(parseExpiry('02/2028'), DateTime.utc(2028, 2, 29));
    expect(parseExpiry('2-2027'), DateTime.utc(2027, 2, 28));
    expect(parseExpiry(' 6 / 2027 '), DateTime.utc(2027, 6, 30));
  });

  test('Arabic digits are accepted', () {
    expect(parseExpiry('١٢/٢٠٢٧'), DateTime.utc(2027, 12, 31));
  });

  test('invalid input returns null', () {
    for (final bad in ['', 'abc', '13/2027', '00/2027', '31/02/2027', '12/27', '2027', '1/1/1999']) {
      expect(parseExpiry(bad), isNull, reason: bad);
    }
  });
}
