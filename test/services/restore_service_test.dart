import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/db/encryption.dart';
import 'package:pharmacy_system/services/restore_service.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

void main() {
  late Directory dir;
  final liveKey = generateDbKey();
  final otherKey = generateDbKey();
  const maxSchema = AppDatabase.currentSchemaVersion;

  setUp(() => dir = Directory.systemTemp.createTempSync('pharm_restore_'));
  tearDown(() => dir.deleteSync(recursive: true));

  AppDatabase open(File f, String? k) => AppDatabase(NativeDatabase(
        f,
        setup: k == null ? null : (raw) => applyDbKey(raw, k),
      ));

  Future<File> makeDb(String name, String? key, String product) async {
    final f = File(p.join(dir.path, name));
    final db = open(f, key);
    await db.into(db.products).insert(
        ProductsCompanion.insert(name: product, minStock: const Value(1)));
    await db.close();
    return f;
  }

  Future<String> firstProduct(File f, String? key) async {
    final db = open(f, key);
    try {
      return (await db.select(db.products).get()).single.name;
    } finally {
      await db.close();
    }
  }

  Directory safety() => Directory(p.join(dir.path, 'safety'));

  test('same-key restore replaces data and keeps a safety copy', () async {
    final live = await makeDb('live.sqlite', liveKey, 'NEW');
    final backup = await makeDb('b.db', liveKey, 'OLD');
    await restoreDatabaseFile(
      backup: backup,
      backupKey: liveKey,
      live: live,
      liveKey: liveKey,
      safetyDir: safety(),
      maxSchema: maxSchema,
      now: DateTime(2026, 12, 20, 9, 5, 7),
    );
    expect(await firstProduct(live, liveKey), 'OLD');
    final copy = File(p.join(safety().path, 'pre-restore-20261220-090507.db'));
    expect(copy.existsSync(), isTrue);
    expect(await firstProduct(copy, liveKey), 'NEW');
    expect(File('${live.path}.restoring').existsSync(), isFalse);
  });

  test('a backup from another device is re-keyed to the live key', () async {
    final live = await makeDb('live.sqlite', liveKey, 'NEW');
    final backup = await makeDb('b.db', otherKey, 'FOREIGN');
    await restoreDatabaseFile(
      backup: backup,
      backupKey: otherKey,
      live: live,
      liveKey: liveKey,
      safetyDir: safety(),
      maxSchema: maxSchema,
    );
    expect(await firstProduct(live, liveKey), 'FOREIGN');
  });

  test('a plain backup gets encrypted with the live key', () async {
    final live = await makeDb('live.sqlite', liveKey, 'NEW');
    final backup = await makeDb('plain.db', null, 'PLAIN');
    await restoreDatabaseFile(
      backup: backup,
      live: live,
      liveKey: liveKey,
      safetyDir: safety(),
      maxSchema: maxSchema,
    );
    expect(isPlainSqlite(live), isFalse);
    expect(await firstProduct(live, liveKey), 'PLAIN');
  });

  test('wrong or missing key fails and leaves the live file untouched', () async {
    final live = await makeDb('live.sqlite', liveKey, 'NEW');
    final backup = await makeDb('b.db', otherKey, 'FOREIGN');
    for (final k in [null, liveKey]) {
      await expectLater(
        restoreDatabaseFile(
          backup: backup,
          backupKey: k,
          live: live,
          liveKey: liveKey,
          safetyDir: safety(),
          maxSchema: maxSchema,
        ),
        throwsA(isA<RestoreException>()),
      );
    }
    expect(await firstProduct(live, liveKey), 'NEW');
    expect(safety().existsSync(), isFalse);
  });

  test('inspectBackup rejects garbage, foreign sqlite and newer schemas', () async {
    final garbage = File(p.join(dir.path, 'g.db'))..writeAsBytesSync(List.filled(500, 7));
    expect(inspectBackup(garbage, maxSchema: maxSchema).ok, isFalse);

    final foreign = File(p.join(dir.path, 'f.db'));
    final raw = sql.sqlite3.open(foreign.path);
    raw.execute('CREATE TABLE t(x)');
    raw.close();
    expect(inspectBackup(foreign, maxSchema: maxSchema).ok, isFalse);

    final good = await makeDb('ok.db', null, 'X');
    expect(inspectBackup(good, maxSchema: maxSchema).ok, isTrue);
    expect(inspectBackup(good, maxSchema: 1).ok, isFalse);
    expect(inspectBackup(File(p.join(dir.path, 'none.db')), maxSchema: maxSchema).ok, isFalse);
  });
}
