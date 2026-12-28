import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/db/encryption.dart';
import 'package:pharmacy_system/data/repositories/settings_repository.dart';
import 'package:pharmacy_system/services/backup_service.dart';

void main() {
  late AppDatabase db;
  late Directory dir;
  late DateTime now;
  late BackupService svc;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    dir = Directory.systemTemp.createTempSync('pharm_backup_');
    now = DateTime(2026, 12, 19, 10, 0, 0);
    svc = BackupService(db, SettingsRepository(db), () async => dir,
        clock: () => now, keep: 3);
    await db.into(db.products).insert(ProductsCompanion.insert(
        name: 'Panadol', minStock: const Value(5)));
  });
  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  test('backup is a valid SQLite copy containing the data', () async {
    final r = await svc.backupNow();
    expect(p.basename(r.path), 'pharmacy-2026-12-19-100000.db');
    expect(r.bytes, greaterThan(1000));
    final copy = AppDatabase(NativeDatabase(File(r.path)));
    addTearDown(copy.close);
    final rows = await copy.select(copy.products).get();
    expect(rows.single.name, 'Panadol');
    expect(Directory(dir.path).listSync().whereType<File>().where(
        (f) => f.path.endsWith('.tmp')), isEmpty);
  });

  test('backupIfDue runs once per day', () async {
    expect(await svc.backupIfDue(), isNotNull);
    now = DateTime(2026, 12, 19, 23, 59);
    expect(await svc.backupIfDue(), isNull);
    now = DateTime(2026, 12, 20, 0, 1);
    expect(await svc.backupIfDue(), isNotNull);
    expect((await svc.list()).length, 2);
  });

  test('rotation keeps only the newest N', () async {
    for (var d = 1; d <= 5; d++) {
      now = DateTime(2026, 12, d, 9);
      await svc.backupNow();
    }
    final names = (await svc.list()).map((f) => p.basename(f.path)).toList();
    expect(names, [
      'pharmacy-2026-12-05-090000.db',
      'pharmacy-2026-12-04-090000.db',
      'pharmacy-2026-12-03-090000.db',
    ]);
  });

  test('foreign files in the folder are never deleted', () async {
    File(p.join(dir.path, 'notes.txt')).writeAsStringSync('keep me');
    for (var d = 1; d <= 5; d++) {
      now = DateTime(2026, 12, d, 9);
      await svc.backupNow();
    }
    expect(File(p.join(dir.path, 'notes.txt')).existsSync(), isTrue);
  });

  test('a failing backup is recorded, never thrown, and retried', () async {
    final bad = BackupService(db, SettingsRepository(db),
        () async => Directory(p.join(dir.path, 'a\u0000b')),
        clock: () => now);
    expect(await bad.backupIfDue(), isNull);
    final err = await SettingsRepository(db).get(SettingKeys.lastBackupError);
    expect(err, isNotEmpty);
    expect(await bad.lastBackupAt(), isNull); // so it is still due next time
  });

  test('lastBackupAt is stored', () async {
    expect(await svc.lastBackupAt(), isNull);
    await svc.backupNow();
    expect(await svc.lastBackupAt(), now);
  });

  test('old plain backups are encrypted in place; encrypted and foreign files are left', () async {
    final key = generateDbKey();
    final keyed = BackupService(db, SettingsRepository(db), () async => dir,
        clock: () => now, keep: 3, keyProvider: () async => key);
    final plain = await svc.backupNow(); // no key provider: a plain copy
    expect(isPlainSqlite(File(plain.path)), isTrue);
    final foreign = File(p.join(dir.path, 'notes.db'))..writeAsStringSync('mine');

    expect(await keyed.encryptLegacyBackups(), 1);
    expect(isPlainSqlite(File(plain.path)), isFalse);
    verifyDbKey(File(plain.path), key); // opens with the key
    expect(foreign.readAsStringSync(), 'mine');
    expect(await keyed.encryptLegacyBackups(), 0, reason: 'second run has nothing to do');
    expect(Directory(dir.path).listSync().where((e) => e.path.endsWith('.pre-encrypt')), isEmpty);
  });
}
