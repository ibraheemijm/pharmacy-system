import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/clock_guard_repository.dart';
import 'package:pharmacy_system/data/repositories/settings_repository.dart';

void main() {
  late AppDatabase db;
  late DateTime now;
  late ClockGuardRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime(2026, 12, 20, 9);
    repo = ClockGuardRepository(db, SettingsRepository(db), clock: () => now);
  });
  tearDown(() => db.close());

  Future<int> auditCount(String action) async => (await db.select(db.auditLog).get())
      .where((a) => a.action == action)
      .length;

  test('the mark only moves forward while the clock is sane', () async {
    expect((await repo.touch()).suspicious, isFalse);
    now = DateTime(2026, 12, 20, 10);
    await repo.touch();
    now = DateTime(2026, 12, 20, 9, 55); // 5 min back: within tolerance
    expect((await repo.check()).suspicious, isFalse);
    await repo.touch(); // must not lower the mark
    now = DateTime(2026, 12, 20, 9, 40); // 20 min behind the 10:00 mark
    expect((await repo.check()).suspicious, isTrue);
  });

  test('a clock set back is flagged, logged once, and the mark is kept',
      () async {
    await repo.touch();
    now = DateTime(2026, 12, 19, 9); // a day back
    final c = await repo.touch();
    expect(c.suspicious, isTrue);
    await repo.touch();
    await repo.touch();
    expect(await auditCount('clock.suspicious'), 1);
    expect((await repo.check()).suspicious, isTrue);
  });

  test('owner acknowledgement resets the mark and is audited', () async {
    await repo.touch();
    now = DateTime(2026, 12, 19, 9);
    expect((await repo.check()).suspicious, isTrue);
    await repo.acknowledge();
    expect((await repo.check()).suspicious, isFalse);
    expect(await auditCount('clock.acknowledged'), 1);
    now = DateTime(2026, 12, 19, 10);
    expect((await repo.touch()).suspicious, isFalse);
  });
}
