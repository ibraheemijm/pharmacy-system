import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/app_version.dart';
import 'package:pharmacy_system/domain/app_version.dart';

void main() {
  test('parsing', () {
    expect(AppVersion.tryParse('1.2.3'), const AppVersion(1, 2, 3));
    expect(AppVersion.tryParse('v1.2.3+4'), const AppVersion(1, 2, 3, 4));
    expect(AppVersion.tryParse('1.2'), isNull);
    expect(AppVersion.tryParse('1.2.x'), isNull);
    expect(AppVersion.tryParse(''), isNull);
  });

  test('ordering is numeric, not textual', () {
    bool newer(String a, String b) =>
        AppVersion.tryParse(a)!.isNewerThan(AppVersion.tryParse(b)!);
    expect(newer('1.10.0', '1.9.9'), isTrue);
    expect(newer('1.0.1', '1.0.0+9'), isTrue);
    expect(newer('1.0.0+2', '1.0.0+1'), isTrue);
    expect(newer('1.0.0', '1.0.0'), isFalse);
    expect(newer('0.9.9', '1.0.0'), isFalse);
  });

  test('toString round trip', () {
    expect(const AppVersion(1, 2, 3).toString(), '1.2.3');
    expect(const AppVersion(1, 2, 3, 4).toString(), '1.2.3+4');
  });

  test('appVersion constant matches pubspec.yaml', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    expect(line.substring('version:'.length).trim(), appVersion);
  });
}
