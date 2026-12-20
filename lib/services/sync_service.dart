// Upload side of cloud sync (P7-02, D-010/D-046). Reads the local outbox,
// uploads whole rows parent-tables-first, and marks them done only after the
// server accepted them. Safe to interrupt and to repeat: mutable tables use
// upsert, append-only tables use ignore-duplicates.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/db/app_database.dart';
import '../data/sync/sync_schema.dart';

class SyncException implements Exception {
  SyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SyncConfig {
  const SyncConfig({
    required this.url,
    required this.anonKey,
    required this.email,
    required this.password,
  });

  factory SyncConfig.fromJson(Map<String, Object?> j) => SyncConfig(
        url: '${j['url']}',
        anonKey: '${j['anonKey']}',
        email: '${j['email']}',
        password: '${j['password']}',
      );

  final String url;
  final String anonKey;
  final String email;
  final String password;

  Map<String, Object?> toJson() =>
      {'url': url, 'anonKey': anonKey, 'email': email, 'password': password};

  @override
  bool operator ==(Object other) =>
      other is SyncConfig &&
      other.url == url &&
      other.anonKey == anonKey &&
      other.email == email &&
      other.password == password;

  @override
  int get hashCode => Object.hash(url, anonKey, email, password);
}

/// Sync credentials live in the Windows secure store, never in the DB/repo.
class SyncConfigStore {
  SyncConfigStore([FlutterSecureStorage? storage])
      : _s = storage ?? const FlutterSecureStorage();

  static const _name = 'pharmacy_sync_v1';
  final FlutterSecureStorage _s;

  Future<SyncConfig?> read() async {
    try {
      final v = await _s.read(key: _name);
      if (v == null) return null;
      return SyncConfig.fromJson((jsonDecode(v) as Map).cast<String, Object?>());
    } on Object {
      return null;
    }
  }

  Future<void> write(SyncConfig c) => _s.write(key: _name, value: jsonEncode(c.toJson()));

  Future<void> clear() => _s.delete(key: _name);
}

abstract class SyncTransport {
  /// Proves the credentials work (throws [SyncException] otherwise).
  Future<void> check();

  Future<void> upsert(String table, List<Map<String, Object?>> rows, {required bool append});
}

/// Supabase REST (PostgREST) + GoTrue password sign-in.
class SupabaseTransport implements SyncTransport {
  SupabaseTransport(this.config, {this.allowInsecureLoopback = false});

  final SyncConfig config;
  final bool allowInsecureLoopback;
  String? _token;
  DateTime _expires = DateTime.fromMillisecondsSinceEpoch(0);

  Uri _uri(String path, [Map<String, String>? q]) {
    final base = Uri.parse(config.url.replaceAll(RegExp(r'/+$'), ''));
    final ok = base.scheme == 'https' ||
        (allowInsecureLoopback && base.scheme == 'http' && base.host == '127.0.0.1');
    if (!ok) throw SyncException('رابط Supabase يجب أن يكون https');
    return base.replace(path: '${base.path}$path', queryParameters: q);
  }

  Future<(int, String)> _send(String method, Uri uri, Map<String, String> headers, String? body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.openUrl(method, uri).timeout(const Duration(seconds: 20));
      headers.forEach(req.headers.set);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(body));
      }
      final res = await req.close().timeout(const Duration(seconds: 60));
      final text = await res.transform(utf8.decoder).join();
      return (res.statusCode, text);
    } on SocketException catch (e) {
      throw SyncException('لا يوجد اتصال: ${e.message}');
    } on TimeoutException {
      throw SyncException('انتهت مهلة الاتصال');
    } on HandshakeException {
      throw SyncException('فشل الاتصال الآمن');
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _signIn() async {
    if (_token != null && DateTime.now().isBefore(_expires)) return _token!;
    final (code, text) = await _send(
      'POST',
      _uri('/auth/v1/token', {'grant_type': 'password'}),
      {'apikey': config.anonKey},
      jsonEncode({'email': config.email, 'password': config.password}),
    );
    if (code != 200) {
      throw SyncException(code == 400 || code == 401
          ? 'بريد أو كلمة سر الجهاز غير صحيحة'
          : 'فشل تسجيل الدخول ($code)');
    }
    final j = jsonDecode(text) as Map;
    _token = '${j['access_token']}';
    final secs = (j['expires_in'] as num?)?.toInt() ?? 3600;
    _expires = DateTime.now().add(Duration(seconds: secs > 120 ? secs - 60 : secs ~/ 2));
    return _token!;
  }

  @override
  Future<void> check() async {
    final t = await _signIn();
    // Reading app_members proves the account is a registered member.
    final (code, text) = await _send(
      'GET',
      _uri('/rest/v1/app_members', {'select': 'role'}),
      {'apikey': config.anonKey, 'Authorization': 'Bearer $t'},
      null,
    );
    if (code != 200) throw SyncException('تعذّر قراءة الصلاحيات ($code)');
    if ((jsonDecode(text) as List).isEmpty) {
      throw SyncException('الحساب غير مضاف إلى app_members');
    }
  }

  @override
  Future<void> upsert(String table, List<Map<String, Object?>> rows, {required bool append}) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final t = await _signIn();
      final (code, text) = await _send(
        'POST',
        _uri('/rest/v1/$table', {'on_conflict': 'id'}),
        {
          'apikey': config.anonKey,
          'Authorization': 'Bearer $t',
          'Prefer': 'resolution=${append ? 'ignore' : 'merge'}-duplicates,return=minimal',
        },
        jsonEncode(rows),
      );
      if (code >= 200 && code < 300) return;
      if (code == 401 && attempt == 0) {
        _token = null; // expired: sign in again once
        continue;
      }
      var msg = text;
      try {
        msg = '${(jsonDecode(text) as Map)['message'] ?? text}';
      } on Object {
        // keep raw text
      }
      throw SyncException('رفض الخادم $table ($code): $msg');
    }
  }
}

class SyncResult {
  const SyncResult({this.uploaded = 0, this.error});

  final int uploaded;
  final String? error;

  bool get ok => error == null;
}

class SyncService {
  SyncService(this._db, this._transport, {this.chunk = 200, DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final SyncTransport _transport;
  final int chunk;
  final DateTime Function() _now;
  bool _running = false;

  int _secs() => _now().millisecondsSinceEpoch ~/ 1000;

  Future<int> pendingCount() async {
    final r = await _db
        .customSelect('SELECT COUNT(DISTINCT target_table || row_id) AS n FROM sync_outbox WHERE synced_at IS NULL')
        .getSingle();
    return r.read<int>('n');
  }

  /// Uploads everything queued so far. Stops at the first failure so parents
  /// are never skipped; the next run resumes from the same place.
  Future<SyncResult> pushPending() async {
    if (_running) return const SyncResult();
    _running = true;
    var uploaded = 0;
    try {
      for (final t in syncTables) {
        final snap = await _db
            .customSelect(
              'SELECT COALESCE(MAX(rowid), 0) AS m FROM sync_outbox WHERE synced_at IS NULL AND target_table = ?',
              variables: [Variable.withString(t.name)],
            )
            .getSingle();
        final maxRow = snap.read<int>('m');
        if (maxRow == 0) continue;
        while (true) {
          final idRows = await _db.customSelect(
            'SELECT DISTINCT row_id FROM sync_outbox WHERE synced_at IS NULL AND target_table = ? AND rowid <= ? LIMIT ?',
            variables: [Variable.withString(t.name), Variable.withInt(maxRow), Variable.withInt(chunk)],
          ).get();
          if (idRows.isEmpty) break;
          final ids = [for (final r in idRows) r.read<String>('row_id')];
          final marks = List.filled(ids.length, '?').join(',');
          final vars = [for (final i in ids) Variable.withString(i)];
          final local = await _db
              .customSelect('SELECT * FROM ${t.name} WHERE id IN ($marks)', variables: vars)
              .get();
          final rows = [for (final r in local) toCloudRow(t.name, r.data)];
          try {
            if (rows.isNotEmpty) await _transport.upsert(t.name, rows, append: t.append);
          } on Object catch (e) {
            final msg = '$e';
            await _db.customUpdate(
              'UPDATE sync_outbox SET attempts = attempts + 1, last_error = ? '
              'WHERE synced_at IS NULL AND target_table = ? AND row_id IN ($marks)',
              variables: [Variable.withString(msg), Variable.withString(t.name), ...vars],
            );
            return SyncResult(uploaded: uploaded, error: msg);
          }
          await _db.customUpdate(
            'UPDATE sync_outbox SET synced_at = ?, last_error = NULL '
            'WHERE synced_at IS NULL AND target_table = ? AND rowid <= ? AND row_id IN ($marks)',
            variables: [Variable.withInt(_secs()), Variable.withString(t.name), Variable.withInt(maxRow), ...vars],
          );
          uploaded += ids.length;
        }
      }
      // Keep a week of history for diagnostics, then tidy.
      await _db.customUpdate(
        'DELETE FROM sync_outbox WHERE synced_at IS NOT NULL AND synced_at < ?',
        variables: [Variable.withInt(_secs() - 7 * 86400)],
      );
      return SyncResult(uploaded: uploaded);
    } finally {
      _running = false;
    }
  }
}

/// Background loop: tries every 30 s while healthy, backs off to 10 min on
/// failures, and picks up configuration changes without a restart.
class SyncRunner {
  SyncRunner({
    required this.db,
    required this.store,
    this.transportFor,
    this.base = const Duration(seconds: 30),
  });

  final AppDatabase Function() db;
  final SyncConfigStore store;
  final SyncTransport Function(SyncConfig)? transportFor;
  final Duration base;

  SyncConfig? _cfg;
  SyncService? _service;
  Duration _delay = Duration.zero;
  Timer? _timer;
  String? lastError;
  DateTime? lastOk;

  void start() => _schedule(const Duration(seconds: 5));

  void stop() => _timer?.cancel();

  void _schedule(Duration d) {
    _timer?.cancel();
    _timer = Timer(d, () async {
      await runNow();
      _schedule(_delay == Duration.zero ? base : _delay);
    });
  }

  /// One attempt now. Returns null when sync is not configured.
  Future<SyncResult?> runNow() async {
    try {
      final cfg = await store.read();
      if (cfg == null) return null;
      if (cfg != _cfg || _service == null) {
        _cfg = cfg;
        _service = SyncService(
          db(),
          transportFor?.call(cfg) ?? SupabaseTransport(cfg),
        );
      }
      final r = await _service!.pushPending();
      if (r.ok) {
        lastError = null;
        lastOk = DateTime.now();
        _delay = Duration.zero;
      } else {
        lastError = r.error;
        _delay = _delay == Duration.zero
            ? const Duration(seconds: 60)
            : Duration(seconds: (_delay.inSeconds * 2).clamp(60, 600));
      }
      return r;
    } on Object catch (e) {
      lastError = '$e';
      _delay = const Duration(seconds: 120);
      return SyncResult(error: '$e');
    }
  }
}
