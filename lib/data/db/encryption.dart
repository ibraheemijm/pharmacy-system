// Database encryption helpers (P6-02, D-041). Pure Dart + package:sqlite3
// (built with SQLite3MultipleCiphers through the build hook in pubspec.yaml).

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

final _plainHeader = Uint8List.fromList('SQLite format 3\u0000'.codeUnits);
final _keyPattern = RegExp(r'^[0-9a-f]{64}$');

/// 256-bit random key as 64 lowercase hex characters.
String generateDbKey([Random? random]) {
  final r = random ?? Random.secure();
  return [for (var i = 0; i < 32; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')]
      .join();
}

bool isValidDbKey(String key) => _keyPattern.hasMatch(key);

void _checkKey(String key) {
  // Only hex ever reaches the PRAGMA text: no quoting / injection issues.
  if (!isValidDbKey(key)) throw ArgumentError('invalid database key');
}

/// True when [file] is an ordinary, unencrypted SQLite database.
bool isPlainSqlite(File file) {
  if (!file.existsSync()) return false;
  final raf = file.openSync();
  try {
    final head = raf.readSync(_plainHeader.length);
    if (head.length < _plainHeader.length) return false;
    for (var i = 0; i < _plainHeader.length; i++) {
      if (head[i] != _plainHeader[i]) return false;
    }
    return true;
  } finally {
    raf.closeSync();
  }
}

/// Unlocks a freshly opened connection. Must be the first statement.
void applyDbKey(Database raw, String key) {
  _checkKey(key);
  raw.execute("PRAGMA key = '$key';");
}

/// Opens [file] with [key] and reads the schema, proving the key is right.
void verifyDbKey(File file, String key) {
  final raw = sqlite3.open(file.path);
  try {
    applyDbKey(raw, key);
    raw.select('SELECT count(*) FROM sqlite_master;');
  } finally {
    raw.close();
  }
}

/// Encrypts an existing plain database in place. A copy is kept beside it until
/// the encrypted file is verified; on any failure the original is restored.
void encryptPlainInPlace(File file, String key) {
  _checkKey(key);
  final safety = File('${file.path}.pre-encrypt');
  file.copySync(safety.path);
  try {
    final raw = sqlite3.open(file.path);
    try {
      raw.execute('PRAGMA wal_checkpoint(TRUNCATE);');
      raw.execute("PRAGMA rekey = '$key';");
    } finally {
      raw.close();
    }
    if (isPlainSqlite(file)) {
      throw StateError('database is still plain after rekey');
    }
    verifyDbKey(file, key);
    safety.deleteSync();
  } on Object {
    safety.copySync(file.path); // restore
    safety.deleteSync();
    rethrow;
  }
}

/// Makes sure [file] (if it exists) is encrypted with [key] before drift opens
/// it. A new file needs nothing: the first connection creates it encrypted.
void prepareEncryptedFile(File file, String key) {
  if (isPlainSqlite(file)) encryptPlainInPlace(file, key);
}

/// Changes the key of an encrypted database file in place.
void rekeyInPlace(File file, String oldKey, String newKey) {
  _checkKey(newKey);
  final raw = sqlite3.open(file.path);
  try {
    applyDbKey(raw, oldKey);
    raw.execute("PRAGMA rekey = '$newKey';");
  } finally {
    raw.close();
  }
  verifyDbKey(file, newKey);
}
