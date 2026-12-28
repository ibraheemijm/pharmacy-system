import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/db/app_database.dart';
import '../data/db/encryption.dart';
import '../data/repositories/settings_repository.dart';

class BackupResult {
  const BackupResult(this.path, this.bytes, this.at);

  final String path;
  final int bytes;
  final DateTime at;
}

/// Local database backups with rotation (P6-01, D-011, D-040).
///
/// A backup is a consistent single-file copy made with `VACUUM INTO` (safe
/// while the app is running), written to a temp name first and renamed, so a
/// crash never leaves a half-written file that looks valid.
class BackupService {
  BackupService(
    this._db,
    this._settings,
    this._dir, {
    DateTime Function()? clock,
    this.keep = 14,
    Future<String?> Function()? keyProvider,
  })  : _clock = clock ?? DateTime.now,
        _key = keyProvider;

  final AppDatabase _db;
  final SettingsRepository _settings;
  final Future<Directory> Function() _dir;
  final DateTime Function() _clock;

  /// Database key; when given, backups are guaranteed to be encrypted with it.
  final Future<String?> Function()? _key;

  /// How many backups to keep (D-011: 14).
  final int keep;

  static final _name = RegExp(r'^pharmacy-\d{4}-\d{2}-\d{2}-\d{6}\.db$');

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String fileNameFor(DateTime t) =>
      'pharmacy-${t.year}-${_two(t.month)}-${_two(t.day)}-'
      '${_two(t.hour)}${_two(t.minute)}${_two(t.second)}.db';

  Future<DateTime?> lastBackupAt() async {
    final v = await _settings.get(SettingKeys.lastBackupAt);
    return v == null ? null : DateTime.tryParse(v);
  }

  /// Makes a backup now. Throws on failure.
  Future<BackupResult> backupNow() async {
    final dir = await _dir();
    await dir.create(recursive: true);
    final now = _clock();
    final target = p.join(dir.path, fileNameFor(now));
    final tmp = '$target.tmp';
    if (File(tmp).existsSync()) File(tmp).deleteSync();
    if (File(target).existsSync()) {
      // Two backups within the same second: the first one wins.
      return BackupResult(target, File(target).lengthSync(), now);
    }
    await _db.customStatement('VACUUM INTO ?', [tmp]);
    final key = await _key?.call();
    if (key != null && isPlainSqlite(File(tmp))) {
      // VACUUM INTO may write an unencrypted copy: never leave one behind.
      encryptPlainInPlace(File(tmp), key);
    }
    await File(tmp).rename(target);
    await _settings.set(SettingKeys.lastBackupAt, now.toIso8601String());
    await _rotate(dir);
    return BackupResult(target, File(target).lengthSync(), now);
  }

  /// Backs up when no backup was made today. Never throws; null = not due or
  /// failed (the failure is stored for the settings screen).
  Future<BackupResult?> backupIfDue() async {
    try {
      final last = await lastBackupAt();
      final now = _clock();
      if (last != null &&
          last.year == now.year &&
          last.month == now.month &&
          last.day == now.day) {
        return null;
      }
      final r = await backupNow();
      await _settings.set(SettingKeys.lastBackupError, '');
      return r;
    } on Object catch (e) {
      try {
        await _settings.set(SettingKeys.lastBackupError, '$e');
      } on Object {
        // nothing more can be done
      }
      return null;
    }
  }

  /// Backups made before encryption existed (P6-01) are plain SQLite files
  /// holding all pharmacy data. Encrypts each one in place with the current
  /// key; returns how many were converted. Never throws (best effort).
  Future<int> encryptLegacyBackups() async {
    final key = await _key?.call();
    if (key == null) return 0;
    var n = 0;
    try {
      for (final f in await list()) {
        try {
          if (isPlainSqlite(f)) {
            encryptPlainInPlace(f, key);
            n++;
          }
        } on Object {
          // leave this one; it is retried on the next start
        }
      }
    } on Object {
      // folder unreadable: nothing to do
    }
    return n;
  }

  Future<List<File>> list() async {
    final dir = await _dir();
    if (!dir.existsSync()) return [];
    final files = [
      for (final e in dir.listSync())
        if (e is File && _name.hasMatch(p.basename(e.path))) e,
    ]..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
    return files;
  }

  Future<void> _rotate(Directory dir) async {
    final files = await list();
    for (final f in files.skip(keep)) {
      try {
        f.deleteSync();
      } on FileSystemException {
        // keep going; it is retried on the next backup
      }
    }
  }
}
