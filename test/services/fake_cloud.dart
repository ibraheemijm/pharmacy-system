import 'package:pharmacy_system/services/sync_service.dart';

/// In-memory stand-in for the Supabase tables: assigns `server_updated_at`
/// per request (rows of one upload share it, like `now()` in a transaction),
/// ignores duplicates for append-only tables and merges others.
class FakeCloud {
  final tables = <String, Map<String, Map<String, Object?>>>{};
  int _clock = 0;
  int fetches = 0;

  /// Table to fail uploads for, to simulate an outage.
  String? failUploadOn;

  String _ts() => DateTime.utc(2026, 1, 1).add(Duration(seconds: ++_clock)).toIso8601String();

  Map<String, Object?>? row(String table, String id) => tables[table]?[id];

  SyncTransport device() => _Device(this);
}

class _Device implements SyncTransport {
  _Device(this.cloud);

  final FakeCloud cloud;

  @override
  Future<void> check() async {}

  @override
  Future<void> upsert(String table, List<Map<String, Object?>> rows, {required bool append}) async {
    if (cloud.failUploadOn == table) throw SyncException('offline');
    final ts = cloud._ts();
    final t = cloud.tables.putIfAbsent(table, () => {});
    for (final r in rows) {
      final id = r['id'] as String;
      if (append && t.containsKey(id)) continue;
      t[id] = {...r, 'server_updated_at': ts};
    }
  }

  @override
  Future<List<Map<String, Object?>>> fetch(String table, {String? cursor, int limit = 500}) async {
    cloud.fetches++;
    final all = (cloud.tables[table] ?? {}).values.toList()
      ..sort((a, b) {
        final c = (a['server_updated_at'] as String).compareTo(b['server_updated_at'] as String);
        return c != 0 ? c : (a['id'] as String).compareTo(b['id'] as String);
      });
    var after = all;
    if (cursor != null) {
      final i = cursor.lastIndexOf('|');
      final ts = cursor.substring(0, i);
      final id = cursor.substring(i + 1);
      after = all.where((r) {
        final rt = r['server_updated_at'] as String;
        return rt.compareTo(ts) > 0 || (rt == ts && (r['id'] as String).compareTo(id) > 0);
      }).toList();
    }
    return after.take(limit).toList();
  }
}
