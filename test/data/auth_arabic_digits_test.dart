import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/auth_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

void main() {
  late AppDatabase db;
  late AuthRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = AuthRepository(db);
    await repo.seedDefaults();
  });
  tearDown(() => db.close());

  test('PIN typed with Arabic digits works with either digit style', () async {
    await repo.createUser(
      username: 'homi',
      displayName: 'Homi',
      pin: '٤٨٢١',
      roleName: roleOwner,
    );
    expect(await repo.login('homi', '4821'), isNotNull);
    expect(await repo.login('homi', '٤٨٢١'), isNotNull);
    expect(await repo.login('homi', '٤٨٢٢'), isNull);
  });
}
