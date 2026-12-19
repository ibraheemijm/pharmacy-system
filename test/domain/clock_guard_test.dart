import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/clock_guard.dart';

void main() {
  final t = DateTime(2026, 12, 20, 12);

  test('no mark yet is fine', () {
    expect(checkClock(now: t, lastSeen: null).suspicious, isFalse);
  });

  test('normal forward time and small backward drift are fine', () {
    expect(checkClock(now: t, lastSeen: t.subtract(const Duration(hours: 5)))
        .suspicious, isFalse);
    expect(checkClock(now: t, lastSeen: t.add(const Duration(minutes: 9)))
        .suspicious, isFalse);
  });

  test('clock set back more than the tolerance is suspicious', () {
    final c = checkClock(now: t, lastSeen: t.add(const Duration(hours: 3, minutes: 10)));
    expect(c.suspicious, isTrue);
    expect(c.behind, const Duration(hours: 3, minutes: 10));
    expect(checkClock(now: t, lastSeen: t.add(const Duration(minutes: 11)))
        .suspicious, isTrue);
  });

  test('exactly at the tolerance is still fine', () {
    expect(checkClock(now: t, lastSeen: t.add(clockTolerance)).suspicious, isFalse);
  });

  test('describeBehind', () {
    expect(describeBehind(const Duration(hours: 3, minutes: 10)), '3 ساعة و 10 دقيقة');
    expect(describeBehind(const Duration(days: 2)), '2 يوم');
    expect(describeBehind(const Duration(seconds: 30)), '0 دقيقة');
  });
}
