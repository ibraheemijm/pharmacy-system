import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<List<Map<String, Object?>>> outbox() async => [
        for (final r in await db
            .customSelect('SELECT target_table, row_id, operation, synced_at FROM sync_outbox ORDER BY rowid')
            .get())
          r.data,
      ];

  test('insert and update of a synced table are queued', () async {
    await db.into(db.suppliers).insert(SuppliersCompanion.insert(id: const Value('s1'), name: 'A'));
    await (db.update(db.suppliers)..where((t) => t.id.equals('s1')))
        .write(const SuppliersCompanion(name: Value('B')));
    final q = await outbox();
    expect(q.length, 2);
    expect(q.every((r) => r['target_table'] == 'suppliers' && r['row_id'] == 's1'), isTrue);
    expect(q.every((r) => r['synced_at'] == null && r['operation'] == 'upsert'), isTrue);
  });

  test('writes while applying cloud data are not queued', () async {
    await db.customStatement("INSERT INTO app_settings (key, value, updated_at) VALUES ('sync_applying','1',0)");
    await db.into(db.suppliers).insert(SuppliersCompanion.insert(id: const Value('s2'), name: 'X'));
    expect(await outbox(), isEmpty);
    await db.customStatement("UPDATE app_settings SET value = '0' WHERE key = 'sync_applying'");
    await db.into(db.suppliers).insert(SuppliersCompanion.insert(id: const Value('s3'), name: 'Y'));
    expect((await outbox()).length, 1);
  });

  test('local-only tables are never queued', () async {
    await db.customStatement("INSERT INTO app_settings (key, value, updated_at) VALUES ('k','v',0)");
    expect(await outbox(), isEmpty);
  });

  test('upgrading a schema-7 database queues the existing rows once', () async {
    final old = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute('''
CREATE TABLE suppliers (
  id TEXT NOT NULL PRIMARY KEY, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
  deleted_at INTEGER NULL, name TEXT NOT NULL, phone TEXT NULL, notes TEXT NULL)''');
      raw.execute('''
CREATE TABLE sync_outbox (
  id TEXT NOT NULL PRIMARY KEY, created_at INTEGER NOT NULL, target_table TEXT NOT NULL,
  row_id TEXT NOT NULL, operation TEXT NOT NULL DEFAULT 'upsert', synced_at INTEGER NULL,
  attempts INTEGER NOT NULL DEFAULT 0, last_error TEXT NULL)''');
      raw.execute('CREATE TABLE app_settings (key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL DEFAULT 0)');
      raw.execute("INSERT INTO suppliers (id, created_at, updated_at, name) VALUES ('old1',0,0,'Old')");
      raw.execute('PRAGMA user_version = 7');
    }));
    addTearDown(old.close);
    final rows = await old
        .customSelect('SELECT target_table, row_id FROM sync_outbox')
        .get();
    expect(rows.map((r) => r.data), [
      {'target_table': 'suppliers', 'row_id': 'old1'},
    ]);
    // triggers exist afterwards
    await old.customStatement("INSERT INTO suppliers (id, created_at, updated_at, name) VALUES ('n',0,0,'N')");
    expect((await old.customSelect('SELECT 1 FROM sync_outbox').get()).length, 2);
  });
}
