import 'package:drift/drift.dart';

import '../db/app_database.dart';

/// Keys stored in `app_settings`.
abstract final class SettingKeys {
  static const pharmacyName = 'pharmacy_name';
  static const phone = 'pharmacy_phone';
  static const receiptFooter = 'receipt_footer';
  static const receiptPaper = 'receipt_paper'; // '58' | '80'
  static const autoPrint = 'auto_print'; // '1' | '0'
  static const lastBackupAt = 'last_backup_at'; // ISO-8601, local time
  static const lastBackupError = 'last_backup_error'; // '' when fine
  static const backupDir = 'backup_dir'; // optional custom folder
  static const updateUrl = 'update_manifest_url'; // https URL of the update manifest
}

class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  Future<String?> get(String key) async {
    final row = await (_db.select(_db.appSettings)
          ..where((s) => s.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> set(String key, String value) =>
      _db.into(_db.appSettings).insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: key,
              value: value,
              updatedAt: Value(DateTime.now().toUtc()),
            ),
          );

  Future<Map<String, String>> all() async => {
        for (final r in await _db.select(_db.appSettings).get()) r.key: r.value,
      };
}
