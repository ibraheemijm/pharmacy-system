// Application updates (P6-04, D-043). Checks a manifest URL, downloads the
// installer, verifies its SHA-256, and only then hands it to the launcher.
// Nothing is installed without the user's explicit confirmation in the UI.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../domain/app_version.dart';

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.url,
    required this.sha256,
    this.notes = '',
  });

  final AppVersion version;
  final Uri url;

  /// Lowercase hex SHA-256 of the installer file.
  final String sha256;
  final String notes;
}

class UpdateException implements Exception {
  UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Parses the manifest:
/// `{"version":"1.2.0+3","url":"https://.../setup.exe","sha256":"<64 hex>","notes":"..."}`
UpdateInfo parseManifest(String text, {bool allowInsecureLoopback = false}) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw UpdateException('ملف التحديث ليس JSON صالحاً');
  }
  if (json is! Map) throw UpdateException('ملف التحديث غير صالح');
  final version = AppVersion.tryParse('${json['version'] ?? ''}');
  if (version == null) throw UpdateException('رقم الإصدار في ملف التحديث غير صالح');
  final url = Uri.tryParse('${json['url'] ?? ''}');
  if (url == null || !_urlAllowed(url, allowInsecureLoopback)) {
    throw UpdateException('رابط التنزيل يجب أن يكون https');
  }
  final hash = '${json['sha256'] ?? ''}'.toLowerCase();
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
    throw UpdateException('بصمة SHA-256 في ملف التحديث غير صالحة');
  }
  return UpdateInfo(
    version: version,
    url: url,
    sha256: hash,
    notes: '${json['notes'] ?? ''}',
  );
}

bool _urlAllowed(Uri u, bool loopbackOk) {
  if (u.scheme == 'https' && u.host.isNotEmpty) return true;
  return loopbackOk &&
      u.scheme == 'http' &&
      (u.host == '127.0.0.1' || u.host == 'localhost');
}

/// Largest manifest / installer we accept (a bigger one is not ours).
const maxManifestBytes = 64 * 1024;
const maxInstallerBytes = 300 * 1024 * 1024;

/// Fixed local name: the file name in a manifest URL is never trusted (it could
/// be `x.bat`, `..`, a device name, ...). Always an .exe we chose.
const installerFileName = 'PharmacySystem-update.exe';

class UpdateService {
  UpdateService({this.allowInsecureLoopback = false});

  /// GET that follows redirects by hand so a hop to plain http (or any
  /// unexpected scheme) is refused instead of silently downgrading.
  Future<HttpClientResponse> _get(HttpClient client, Uri uri) async {
    var current = uri;
    for (var hop = 0; hop < 5; hop++) {
      if (!_urlAllowed(current, allowInsecureLoopback)) {
        throw UpdateException('تحويل إلى رابط غير آمن (يجب https)');
      }
      final req = await client.getUrl(current);
      req.followRedirects = false;
      final res = await req.close().timeout(const Duration(seconds: 30));
      if (res.isRedirect) {
        final loc = res.headers.value(HttpHeaders.locationHeader);
        await res.drain<void>();
        if (loc == null) throw UpdateException('تحويل بلا وجهة');
        current = current.resolve(loc);
        continue;
      }
      return res;
    }
    throw UpdateException('تحويلات كثيرة');
  }

  /// Tests only: lets a local http server stand in for the release host.
  final bool allowInsecureLoopback;

  /// Returns the update when the manifest's version is newer than [current];
  /// null when up to date. Throws [UpdateException] on any problem.
  Future<UpdateInfo?> check(String manifestUrl, String current) async {
    final uri = Uri.tryParse(manifestUrl.trim());
    if (uri == null || !_urlAllowed(uri, allowInsecureLoopback)) {
      throw UpdateException('رابط التحديث يجب أن يكون https');
    }
    final cur = AppVersion.tryParse(current);
    if (cur == null) throw UpdateException('إصدار التطبيق الحالي غير صالح');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final res = await _get(client, uri);
      if (res.statusCode != 200) {
        await res.drain<void>();
        throw UpdateException('تعذّر جلب ملف التحديث (رمز ${res.statusCode})');
      }
      final bytes = <int>[];
      await for (final c in res.timeout(const Duration(seconds: 30))) {
        bytes.addAll(c);
        if (bytes.length > maxManifestBytes) {
          throw UpdateException('ملف التحديث أكبر من المسموح');
        }
      }
      final body = utf8.decode(bytes, allowMalformed: true);
      final info = parseManifest(body, allowInsecureLoopback: allowInsecureLoopback);
      return info.version.isNewerThan(cur) ? info : null;
    } on SocketException catch (e) {
      throw UpdateException('لا يوجد اتصال: ${e.message}');
    } on TimeoutException {
      throw UpdateException('انتهت مهلة الاتصال');
    } on HandshakeException {
      throw UpdateException('فشل الاتصال الآمن بالخادم');
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads the installer into [dir] and verifies its SHA-256. A file that
  /// does not match is deleted and an exception is thrown.
  Future<File> download(
    UpdateInfo info,
    Directory dir, {
    void Function(int received, int? total)? onProgress,
  }) async {
    await dir.create(recursive: true);
    final target = File(p.join(dir.path, installerFileName));
    final tmp = File('${target.path}.part');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final res = await _get(client, info.url);
      if (res.statusCode != 200) {
        await res.drain<void>();
        throw UpdateException('تعذّر تنزيل التحديث (رمز ${res.statusCode})');
      }
      final total = res.contentLength < 0 ? null : res.contentLength;
      if (total != null && total > maxInstallerBytes) {
        await res.drain<void>();
        throw UpdateException('حجم التحديث أكبر من المسموح');
      }
      final sink = tmp.openWrite();
      final digestSink = _DigestCollector();
      final hasher = sha256.startChunkedConversion(digestSink);
      var received = 0;
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 60))) {
          received += chunk.length;
          if (received > maxInstallerBytes) {
            throw UpdateException('حجم التحديث أكبر من المسموح');
          }
          sink.add(chunk);
          hasher.add(chunk);
          onProgress?.call(received, total);
        }
      } on Object {
        await sink.close();
        if (tmp.existsSync()) tmp.deleteSync();
        rethrow;
      }
      await sink.close();
      hasher.close();
      if (digestSink.value.toString() != info.sha256) {
        if (tmp.existsSync()) tmp.deleteSync();
        throw UpdateException('بصمة الملف المنزَّل لا تطابق: التحديث تالف أو مُعبَّث به');
      }
      if (target.existsSync()) target.deleteSync();
      await tmp.rename(target.path);
      return target;
    } on SocketException catch (e) {
      throw UpdateException('انقطع التنزيل: ${e.message}');
    } on TimeoutException {
      throw UpdateException('توقف التنزيل (انتهت المهلة)');
    } finally {
      client.close(force: true);
    }
  }
}

class _DigestCollector implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// Starts the downloaded installer (Windows). The app should exit right after.
Future<void> launchInstaller(File installer) async {
  if (!Platform.isWindows) {
    throw UpdateException('التثبيت التلقائي مدعوم على ويندوز فقط');
  }
  await Process.start(installer.path, const [], mode: ProcessStartMode.detached);
}
