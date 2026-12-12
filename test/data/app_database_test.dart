import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('schema version starts at 1', () {
    expect(db.schemaVersion, 1);
  });

  test('can write and read a setting', () async {
    await db
        .into(db.appSettings)
        .insert(AppSettingsCompanion.insert(key: 'pharmacy_name', value: 'x'));
    final rows = await db.select(db.appSettings).get();
    expect(rows.single.key, 'pharmacy_name');
    expect(rows.single.value, 'x');
  });
}
