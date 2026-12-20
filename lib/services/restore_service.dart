// Restoring a backup (P6-05, D-044). File-level only: the caller closes the
// live database first and asks the user to restart the app afterwards.

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../data/db/encryption.dart';

class RestoreException implements Exception {
  RestoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

class RestoreCheck {
  const RestoreCheck.ok({required this.encrypted, required this.schemaVersion})
      : error = null;
  const RestoreCheck.fail(this.error)
      : encrypted = false,
        schemaVersion = null;

  final String? error;
  final bool encrypted;
  final int? schemaVersion;

  bool get ok => error == null;
}

/// Opens [file] read-only and checks it is a healthy pharmacy database that
/// this app version can use. [key] is needed for an encrypted backup.
RestoreCheck inspectBackup(File file, {String? key, required int maxSchema}) {
  if (!file.existsSync()) return const RestoreCheck.fail('الملف غير موجود');
  final plain = isPlainSqlite(file);
  Database? raw;
  try {
    raw = sqlite3.open(file.path, mode: OpenMode.readOnly);
    if (!plain) {
      if (key == null) {
        return const RestoreCheck.fail('النسخة مشفّرة: أدخل مفتاح الاستعادة');
      }
      applyDbKey(raw, key);
    }
    final tables = {
      for (final r in raw.select("SELECT name FROM sqlite_master WHERE type='table'"))
        r['name'] as String,
    };
    if (!tables.contains('products') || !tables.contains('app_settings')) {
      return const RestoreCheck.fail('هذا الملف ليس نسخة من نظام الصيدلية');
    }
    final integrity = raw.select('PRAGMA integrity_check').first.values.first;
    if (integrity != 'ok') return const RestoreCheck.fail('النسخة تالفة (فشل فحص السلامة)');
    final version = raw.select('PRAGMA user_version').first.values.first as int;
    if (version > maxSchema) {
      return const RestoreCheck.fail('النسخة أحدث من هذا الإصدار من التطبيق: حدّث التطبيق أولاً');
    }
    return RestoreCheck.ok(encrypted: !plain, schemaVersion: version);
  } on SqliteException {
    return RestoreCheck.fail(plain
        ? 'تعذّر فتح الملف: ليس قاعدة بيانات سليمة'
        : 'تعذّر فتح النسخة: المفتاح خاطئ أو الملف تالف');
  } on ArgumentError {
    return const RestoreCheck.fail('مفتاح الاستعادة غير صالح (64 حرفاً من 0-9 و a-f)');
  } finally {
    raw?.close();
  }
}

/// Replaces [live] with [backup]. The database must be closed. The old file is
/// kept in [safetyDir] as `pre-restore-<time>.db` (never rotated away), and the
/// restored file is re-keyed to [liveKey] so the device keeps a single key.
/// Throws [RestoreException] and leaves [live] untouched on any problem.
Future<File> restoreDatabaseFile({
  required File backup,
  String? backupKey,
  required File live,
  required String liveKey,
  required Directory safetyDir,
  required int maxSchema,
  DateTime? now,
}) async {
  final check = inspectBackup(backup, key: backupKey, maxSchema: maxSchema);
  if (!check.ok) throw RestoreException(check.error!);

  final t = (now ?? DateTime.now());
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = '${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}${two(t.second)}';

  final tmp = File('${live.path}.restoring');
  try {
    if (tmp.existsSync()) tmp.deleteSync();
    backup.copySync(tmp.path);
    if (!check.encrypted) {
      encryptPlainInPlace(tmp, liveKey);
    } else if (backupKey != null && backupKey != liveKey) {
      rekeyInPlace(tmp, backupKey, liveKey);
    }
    verifyDbKey(tmp, liveKey);

    Future<void> removeIfExists(String path) async {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    }

    if (live.existsSync()) {
      await safetyDir.create(recursive: true);
      live.copySync(p.join(safetyDir.path, 'pre-restore-$stamp.db'));
    }
    await removeIfExists(live.path);
    await removeIfExists('${live.path}-wal');
    await removeIfExists('${live.path}-shm');
    return await tmp.rename(live.path);
  } on RestoreException {
    rethrow;
  } on Object catch (e) {
    if (tmp.existsSync()) tmp.deleteSync();
    throw RestoreException('فشلت الاستعادة ولم تتغيّر قاعدتك الحالية: $e');
  }
}
