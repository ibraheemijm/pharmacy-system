import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/db/encryption.dart';
import 'package:pharmacy_system/data/repositories/settings_repository.dart';
import 'package:pharmacy_system/services/backup_service.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory dir;
  final key = generateDbKey();
  final otherKey = generateDbKey();

  setUp(() => dir = Directory.systemTemp.createTempSync('pharm_enc_'));
  tearDown(() => dir.deleteSync(recursive: true));

  AppDatabase open(File f, String? k) => AppDatabase(NativeDatabase(
        f,
        setup: k == null ? null : (raw) => applyDbKey(raw, k),
      ));

  Future<void> seed(AppDatabase db) => db.into(db.products).insert(
      ProductsCompanion.insert(name: 'Panadol', minStock: const Value(5)));

  test('key generation and validation', () {
    expect(key.length, 64);
    expect(isValidDbKey(key), isTrue);
    expect(isValidDbKey("x'; DROP TABLE a; --"), isFalse);
    expect(generateDbKey(), isNot(key));
    expect(() => applyDbKey(sqlite3.openInMemory(), 'short'), throwsArgumentError);
  });

  test('a new database is encrypted: no key / wrong key cannot read it', () async {
    final f = File(p.join(dir.path, 'a.sqlite'));
    final db = open(f, key);
    await seed(db);
    await db.close();

    expect(isPlainSqlite(f), isFalse);
    expect(String.fromCharCodes(f.readAsBytesSync()).contains('Panadol'), isFalse);

    final noKey = open(f, null);
    await expectLater(noKey.select(noKey.products).get(), throwsA(anything));
    await noKey.close();

    final wrong = open(f, otherKey);
    await expectLater(wrong.select(wrong.products).get(), throwsA(anything));
    await wrong.close();

    final good = open(f, key);
    expect((await good.select(good.products).get()).single.name, 'Panadol');
    await good.close();
  });

  test('an existing plain database is encrypted in place, data intact', () async {
    final f = File(p.join(dir.path, 'plain.sqlite'));
    final plain = open(f, null);
    await seed(plain);
    await plain.close();
    expect(isPlainSqlite(f), isTrue);

    prepareEncryptedFile(f, key);

    expect(isPlainSqlite(f), isFalse);
    expect(File('${f.path}.pre-encrypt').existsSync(), isFalse);
    final db = open(f, key);
    expect((await db.select(db.products).get()).single.name, 'Panadol');
    await db.close();
  });

  test('preparing a missing or already encrypted file is a no-op', () async {
    final f = File(p.join(dir.path, 'new.sqlite'));
    prepareEncryptedFile(f, key);
    expect(f.existsSync(), isFalse);
    final db = open(f, key);
    await seed(db);
    await db.close();
    prepareEncryptedFile(f, key);
    final again = open(f, key);
    expect((await again.select(again.products).get()).length, 1);
    await again.close();
  });

  test('backups of an encrypted database stay encrypted with the same key',
      () async {
    final f = File(p.join(dir.path, 'live.sqlite'));
    final db = open(f, key);
    await seed(db);
    final svc = BackupService(
      db,
      SettingsRepository(db),
      () async => Directory(p.join(dir.path, 'bk')),
      keyProvider: () async => key,
    );
    final r = await svc.backupNow();
    final copy = File(r.path);
    expect(isPlainSqlite(copy), isFalse);
    expect(String.fromCharCodes(copy.readAsBytesSync()).contains('Panadol'), isFalse);
    await db.close();

    final noKey = open(copy, null);
    await expectLater(noKey.select(noKey.products).get(), throwsA(anything));
    await noKey.close();
    final good = open(copy, key);
    expect((await good.select(good.products).get()).single.name, 'Panadol');
    await good.close();
  });
}
