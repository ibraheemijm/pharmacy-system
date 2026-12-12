import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/pin_hash.dart';

String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('PBKDF2-HMAC-SHA256 known answers (RFC test vectors)', () {
    expect(
      hex(pbkdf2Sha256(utf8.encode('password'), utf8.encode('salt'), 1)),
      '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
    );
    expect(
      hex(pbkdf2Sha256(utf8.encode('password'), utf8.encode('salt'), 2)),
      'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
    );
  });

  test('hash is stable for same pin+salt and differs otherwise', () {
    final a = hashPin('1234', 'salt1');
    expect(hashPin('1234', 'salt1'), a);
    expect(hashPin('1234', 'salt2'), isNot(a));
    expect(hashPin('1235', 'salt1'), isNot(a));
    expect(a.startsWith('pbkdf2-sha256\$$defaultPinIterations\$'), isTrue);
  });

  test('verifyPin accepts the right pin only', () {
    final salt = generateSalt();
    final h = hashPin('4821', salt);
    expect(verifyPin('4821', salt, h), isTrue);
    expect(verifyPin('4822', salt, h), isFalse);
    expect(verifyPin('4821', 'other', h), isFalse);
  });

  test('verifyPin honours the stored iteration count', () {
    final h = hashPin('1111', 's', iterations: 3);
    expect(verifyPin('1111', 's', h), isTrue);
    expect(verifyPin('1112', 's', h), isFalse);
  });

  test('verifyPin rejects malformed stored hashes', () {
    expect(verifyPin('1234', 's', 'garbage'), isFalse);
    expect(verifyPin('1234', 's', 'md5\$1\$abc'), isFalse);
    expect(verifyPin('1234', 's', 'pbkdf2-sha256\$x\$abc'), isFalse);
  });

  test('salts are random and long enough', () {
    final a = generateSalt();
    final b = generateSalt();
    expect(a, isNot(b));
    expect(base64.decode(a).length, 16);
  });

  test('PIN validation', () {
    expect(isValidPin('1234'), isTrue);
    expect(isValidPin('12345678'), isTrue);
    expect(isValidPin('123'), isFalse);
    expect(isValidPin('123456789'), isFalse);
    expect(isValidPin('12a4'), isFalse);
    expect(isValidPin(''), isFalse);
  });
}
