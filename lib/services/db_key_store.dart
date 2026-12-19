import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/db/encryption.dart';

/// Keeps the database key in the operating system's secure storage
/// (Windows Credential Manager / DPAPI), never in the repository or beside
/// the database file (D-041).
class DbKeyStore {
  DbKeyStore([FlutterSecureStorage? storage])
      : _s = storage ?? const FlutterSecureStorage();

  static const _name = 'pharmacy_db_key_v1';
  final FlutterSecureStorage _s;

  Future<String?> read() async {
    final v = await _s.read(key: _name);
    return (v != null && isValidDbKey(v)) ? v : null;
  }

  Future<String> readOrCreate() async {
    final existing = await read();
    if (existing != null) return existing;
    final key = generateDbKey();
    await _s.write(key: _name, value: key);
    return key;
  }

  Future<void> write(String key) async {
    if (!isValidDbKey(key)) throw ArgumentError('invalid database key');
    await _s.write(key: _name, value: key);
  }
}

class DbKeyMissingException implements Exception {
  @override
  String toString() =>
      'مفتاح تشفير قاعدة البيانات غير موجود على هذا الجهاز. أدخل مفتاح الاستعادة.';
}
