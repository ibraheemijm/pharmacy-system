import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/services/update_service.dart';

void main() {
  late HttpServer server;
  late Directory tmp;
  final payload = List<int>.generate(50000, (i) => i % 251);
  final goodHash = sha256.convert(payload).toString();
  var manifest = '';
  var tamper = false;
  var hopTarget = '';

  String base() => 'http://127.0.0.1:${server.port}';
  UpdateService svc() => UpdateService(allowInsecureLoopback: true);

  String manifestJson({String version = '2.0.0+1', String? hash}) => jsonEncode({
        'version': version,
        'url': '${base()}/setup.exe',
        'sha256': hash ?? goodHash,
        'notes': 'ميزات جديدة',
      });

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('pharm_upd_');
    tamper = false;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      if (req.uri.path == '/latest.json') {
        req.response.write(manifest);
      } else if (req.uri.path == '/hop') {
        req.response.statusCode = 302;
        req.response.headers.set('location', hopTarget);
      } else if (req.uri.path == '/huge.json') {
        req.response.write(' ' * (maxManifestBytes + 10));
      } else if (req.uri.path == '/setup.exe' || req.uri.path.endsWith('/evil.bat')) {
        req.response.add(tamper ? [...payload, 1] : payload);
      } else {
        req.response.statusCode = 404;
      }
      await req.response.close();
    });
    manifest = manifestJson();
  });
  tearDown(() async {
    await server.close(force: true);
    tmp.deleteSync(recursive: true);
  });

  test('newer manifest is reported, same or older is not', () async {
    final info = await svc().check('${base()}/latest.json', '0.1.0+1');
    expect(info!.version.toString(), '2.0.0+1');
    expect(info.notes, 'ميزات جديدة');
    expect(await svc().check('${base()}/latest.json', '2.0.0+1'), isNull);
    expect(await svc().check('${base()}/latest.json', '3.0.0'), isNull);
  });

  test('bad manifests are rejected with a clear error', () async {
    for (final bad in [
      'not json',
      '[]',
      jsonEncode({'version': 'x', 'url': '${base()}/a', 'sha256': goodHash}),
      jsonEncode({'version': '2.0.0', 'url': 'ftp://x/a', 'sha256': goodHash}),
      jsonEncode({'version': '2.0.0', 'url': '${base()}/a', 'sha256': 'abc'}),
    ]) {
      manifest = bad;
      await expectLater(svc().check('${base()}/latest.json', '1.0.0'),
          throwsA(isA<UpdateException>()));
    }
  });

  test('plain http to a real host is refused; 404 is reported', () async {
    await expectLater(UpdateService().check('http://example.com/a.json', '1.0.0'),
        throwsA(isA<UpdateException>()));
    await expectLater(svc().check('${base()}/missing.json', '1.0.0'),
        throwsA(isA<UpdateException>()));
  });

  test('download verifies the SHA-256 and reports progress', () async {
    final info = (await svc().check('${base()}/latest.json', '1.0.0'))!;
    var last = 0;
    final f = await svc().download(info, tmp, onProgress: (r, t) => last = r);
    expect(f.lengthSync(), payload.length);
    expect(last, payload.length);
    expect(sha256.convert(f.readAsBytesSync()).toString(), goodHash);
    expect(tmp.listSync().where((e) => e.path.endsWith('.part')), isEmpty);
  });

  test('a tampered download is deleted and refused', () async {
    final info = (await svc().check('${base()}/latest.json', '1.0.0'))!;
    tamper = true;
    await expectLater(svc().download(info, tmp), throwsA(isA<UpdateException>()));
    expect(tmp.listSync(), isEmpty);
  });

  test('the local file name is fixed, whatever the URL says', () async {
    final info = UpdateInfo(
      version: (await svc().check('${base()}/latest.json', '1.0.0'))!.version,
      url: Uri.parse('${base()}/x/evil.bat'),
      sha256: goodHash,
    );
    final f = await svc().download(info, tmp);
    expect(f.path.endsWith(installerFileName), isTrue);
    expect(tmp.listSync().single.path.endsWith('.bat'), isFalse);
  });

  test('a redirect to plain http on another host is refused', () async {
    hopTarget = 'http://example.com/latest.json';
    await expectLater(
      svc().check('${base()}/hop', '1.0.0'),
      throwsA(isA<UpdateException>().having((e) => e.message, 'm', contains('غير آمن'))),
    );
  });

  test('a redirect to the same trusted origin is followed', () async {
    hopTarget = '${base()}/latest.json';
    expect(await svc().check('${base()}/hop', '1.0.0'), isNotNull);
  });

  test('an oversized manifest is rejected', () async {
    await expectLater(
      svc().check('${base()}/huge.json', '1.0.0'),
      throwsA(isA<UpdateException>()),
    );
  });
}
