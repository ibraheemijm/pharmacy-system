import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/expiry_radar.dart';

void main() {
  final today = DateTime.utc(2026, 12, 12);
  DateTime inDays(int n) => today.add(Duration(days: n));

  test('bucket boundaries', () {
    expect(expiryBucket(inDays(-1), today), ExpiryBucket.expired);
    expect(expiryBucket(inDays(0), today), ExpiryBucket.within30);
    expect(expiryBucket(inDays(30), today), ExpiryBucket.within30);
    expect(expiryBucket(inDays(31), today), ExpiryBucket.within60);
    expect(expiryBucket(inDays(60), today), ExpiryBucket.within60);
    expect(expiryBucket(inDays(61), today), ExpiryBucket.within90);
    expect(expiryBucket(inDays(90), today), ExpiryBucket.within90);
    expect(expiryBucket(inDays(91), today), ExpiryBucket.ok);
  });

  test('daysUntilExpiry ignores time of day', () {
    expect(
        daysUntilExpiry(DateTime.utc(2026, 12, 13, 23), DateTime.utc(2026, 12, 12, 1)),
        1);
  });

  test('low stock rule', () {
    expect(isLowStock(stockBase: 5, minStockBase: 10), isTrue);
    expect(isLowStock(stockBase: 10, minStockBase: 10), isTrue);
    expect(isLowStock(stockBase: 11, minStockBase: 10), isFalse);
    expect(isLowStock(stockBase: 0, minStockBase: 0), isFalse);
  });
}
