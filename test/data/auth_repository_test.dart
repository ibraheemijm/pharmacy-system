import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/auth_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

void main() {
  late AppDatabase db;
  late DateTime now;
  late AuthRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime.utc(2026, 12, 12, 8);
    repo = AuthRepository(db, clock: () => now);
    await repo.seedDefaults();
  });
  tearDown(() => db.close());

  Future<void> addOwner() => repo.createUser(
        username: 'Homi',
        displayName: 'Homi',
        pin: '4821',
        roleName: roleOwner,
      );

  test('seedDefaults is idempotent and complete', () async {
    await repo.seedDefaults();
    expect((await db.select(db.permissions).get()).length,
        allPermissions.length);
    expect((await db.select(db.roles).get()).map((r) => r.name).toSet(),
        {roleOwner, rolePharmacist, roleCashier});
  });

  test('needsSetup flips after the first user', () async {
    expect(await repo.needsSetup(), isTrue);
    await addOwner();
    expect(await repo.needsSetup(), isFalse);
  });

  test('login succeeds with right PIN; username is case-insensitive', () async {
    await addOwner();
    final s = await repo.login('  homi ', '4821');
    expect(s, isNotNull);
    expect(s!.user.displayName, 'Homi');
    expect(s.can(Perm.userManage), isTrue);
  });

  test('wrong PIN and unknown user return null', () async {
    await addOwner();
    expect(await repo.login('homi', '0000'), isNull);
    expect(await repo.login('nobody', '4821'), isNull);
  });

  test('cashier has limited permissions', () async {
    await repo.createUser(
      username: 'sara',
      displayName: 'Sara',
      pin: '1357',
      roleName: roleCashier,
    );
    final s = (await repo.login('sara', '1357'))!;
    expect(s.can(Perm.saleCreate), isTrue);
    expect(s.can(Perm.userManage), isFalse);
    expect(s.can(Perm.reportView), isFalse);
  });

  test('inactive user cannot log in', () async {
    await addOwner();
    await (db.update(db.users)).write(
      const UsersCompanion(isActive: Value(false)),
    );
    expect(await repo.login('homi', '4821'), isNull);
  });

  test('invalid PIN is rejected when creating a user', () async {
    expect(
      () => repo.createUser(
        username: 'x',
        displayName: 'X',
        pin: '12',
        roleName: roleCashier,
      ),
      throwsArgumentError,
    );
  });

  test('locks after 5 failures, even with the right PIN, then unlocks', () async {
    await addOwner();
    for (var i = 0; i < AuthRepository.maxFailedAttempts; i++) {
      expect(await repo.login('homi', '0000'), isNull);
    }
    await expectLater(
      repo.login('homi', '4821'),
      throwsA(isA<LoginLockedException>()),
    );
    now = now.add(const Duration(minutes: 6));
    expect(await repo.login('homi', '4821'), isNotNull);
  });

  test('a successful login resets the failure count', () async {
    await addOwner();
    for (var i = 0; i < 4; i++) {
      await repo.login('homi', '0000');
    }
    now = now.add(const Duration(seconds: 5));
    expect(await repo.login('homi', '4821'), isNotNull);
    now = now.add(const Duration(seconds: 5));
    for (var i = 0; i < 4; i++) {
      expect(await repo.login('homi', '0000'), isNull);
    }
  });

  test('logins are written to the audit log', () async {
    await addOwner();
    await repo.login('homi', '0000');
    await repo.login('homi', '4821');
    final actions =
        (await db.select(db.auditLog).get()).map((a) => a.action).toList();
    expect(actions, containsAll(['user.create', 'login.failed', 'login.success']));
  });
}
