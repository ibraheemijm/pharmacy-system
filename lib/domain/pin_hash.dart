// PIN hashing (PBKDF2-HMAC-SHA256). Pure Dart, see docs/DECISIONS.md D-019.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

const defaultPinIterations = 20000;

/// PIN rule: 4 to 8 digits.
bool isValidPin(String pin) => RegExp(r'^\d{4,8}$').hasMatch(pin);

/// Random salt (16 bytes, base64).
String generateSalt([Random? random]) {
  final rng = random ?? Random.secure();
  return base64.encode(List<int>.generate(16, (_) => rng.nextInt(256)));
}

/// PBKDF2-HMAC-SHA256 producing one 32-byte block (RFC 8018).
Uint8List pbkdf2Sha256(
  List<int> password,
  List<int> salt,
  int iterations,
) {
  if (iterations < 1) {
    throw ArgumentError.value(iterations, 'iterations', 'must be >= 1');
  }
  final hmac = Hmac(sha256, password);
  var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
  final result = List<int>.from(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < result.length; j++) {
      result[j] ^= u[j];
    }
  }
  return Uint8List.fromList(result);
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Returns `pbkdf2-sha256$<iterations>$<hex>` so the cost can change later
/// without breaking existing users.
String hashPin(
  String pin,
  String salt, {
  int iterations = defaultPinIterations,
}) {
  final digest = pbkdf2Sha256(utf8.encode(pin), utf8.encode(salt), iterations);
  return 'pbkdf2-sha256\$$iterations\$${_hex(digest)}';
}

bool _constantTimeEquals(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

/// Verifies [pin] against a stored hash produced by [hashPin].
bool verifyPin(String pin, String salt, String storedHash) {
  final parts = storedHash.split('\$');
  if (parts.length != 3 || parts[0] != 'pbkdf2-sha256') return false;
  final iterations = int.tryParse(parts[1]);
  if (iterations == null || iterations < 1) return false;
  return _constantTimeEquals(
    hashPin(pin, salt, iterations: iterations),
    storedHash,
  );
}
