import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/services/sync_service.dart';

class FakeTransport implements SyncTransport {
  final calls = <(String, List<Map<String, Object?>>, bool)>[];
  String? failOn;

  @override
  Future<void> check() async {}

  @override
  Future<List<Map<String, Object?>>> fetch(String table, {String? cursor, int limit = 500}) async => [];

  @override
  Future<void> upsert(String table, List<Map<String, Object?>> rows, {required bool append}) async {
    if (failOn == table) throw SyncException('boom $table');
    calls.add((table, rows, append));
  }

  List<String> get tables => [for (final c in calls) c.$1];
}

void main() {
  late AppDatabase db;
  late FakeTransport tr;
  late SyncService svc;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    tr = FakeTransport();
    svc = SyncService(db, tr, chunk: 2);
  });
  tearDown(() => db.close());

  Future<void> seedParties() async {
    await db.into(db.customers).insert(CustomersCompanion.insert(id: const Value('c1'), name: 'C'));
    await db.into(db.customerLedger).insert(CustomerLedgerCompanion.insert(
        id: const Value('l1'), customerId: 'c1', type: 'invoice', amount: 50));
  }

  test('parents upload before children; append-only tables flagged', () async {
    await seedParties();
    final r = await svc.pushPending();
    expect(r.ok, isTrue);
    expect(tr.tables, ['customers', 'customer_ledger']);
    expect(tr.calls[0].$3, isFalse);
    expect(tr.calls[1].$3, isTrue);
    expect(await svc.pendingCount(), 0);
    // nothing left: a second run sends nothing
    tr.calls.clear();
    await svc.pushPending();
    expect(tr.calls, isEmpty);
  });

  test('rows are mapped: ISO dates, real booleans, no PIN secrets', () async {
    await db.into(db.roles).insert(RolesCompanion.insert(id: const Value('r1'), name: 'owner'));
    await db.into(db.users).insert(UsersCompanion.insert(
        id: const Value('u1'), username: 'ali', displayName: 'Ali', pinHash: 'HASH', pinSalt: 'SALT', roleId: 'r1'));
    await svc.pushPending();
    final user = tr.calls.firstWhere((c) => c.$1 == 'users').$2.single;
    expect(user.containsKey('pin_hash'), isFalse);
    expect(user.containsKey('pin_salt'), isFalse);
    expect(user['is_active'], true);
    expect(user['created_at'], matches(RegExp(r'^\d{4}-\d\d-\d\dT.*Z$')));
    expect(user['deleted_at'], isNull);
    expect(jsonEncode(user), isNot(contains('HASH')));
  });

  test('several changes to one row upload it once; chunks respected', () async {
    for (var i = 0; i < 5; i++) {
      await db.into(db.suppliers).insert(SuppliersCompanion.insert(id: Value('s$i'), name: 'S$i'));
    }
    for (var i = 0; i < 3; i++) {
      await (db.update(db.suppliers)..where((t) => t.id.equals('s0')))
          .write(SuppliersCompanion(name: Value('v$i')));
    }
    await svc.pushPending();
    final sent = [for (final c in tr.calls) ...c.$2.map((r) => r['id'])];
    expect(sent.toSet().length, 5);
    expect(sent.length, 5);
    expect(tr.calls.length, 3); // 2 + 2 + 1
    expect(tr.calls.expand((c) => c.$2).firstWhere((r) => r['id'] == 's0')['name'], 'v2');
  });

  test('failure midway keeps the rest queued and resumes without re-sending', () async {
    await seedParties();
    tr.failOn = 'customer_ledger';
    final r1 = await svc.pushPending();
    expect(r1.ok, isFalse);
    expect(r1.error, contains('boom'));
    expect(tr.tables, ['customers']);
    expect(await svc.pendingCount(), 1);
    final err = await db
        .customSelect("SELECT attempts, last_error FROM sync_outbox WHERE target_table = 'customer_ledger'")
        .getSingle();
    expect(err.read<int>('attempts'), 1);
    expect(err.read<String>('last_error'), contains('boom'));

    tr.failOn = null;
    tr.calls.clear();
    final r2 = await svc.pushPending();
    expect(r2.ok, isTrue);
    expect(tr.tables, ['customer_ledger']);
    expect(await svc.pendingCount(), 0);
  });

  test('a change made after a successful sync is queued again', () async {
    await seedParties();
    await svc.pushPending();
    tr.calls.clear();
    await (db.update(db.customers)..where((t) => t.id.equals('c1')))
        .write(const CustomersCompanion(name: Value('C2')));
    expect(await svc.pendingCount(), 1);
    await svc.pushPending();
    expect(tr.tables, ['customers']);
    expect(tr.calls.single.$2.single['name'], 'C2');
  });

  group('SupabaseTransport over a loopback server', () {
    late HttpServer server;
    final seen = <String>[];
    var rejectOnce = false;
    var members = '[{"role":"device"}]';
    var upsertCode = 201;

    setUp(() async {
      seen.clear();
      rejectOnce = false;
      members = '[{"role":"device"}]';
      upsertCode = 201;
      server = await HttpServer.bind('127.0.0.1', 0);
      server.listen((req) async {
        final body = await utf8.decoder.bind(req).join();
        seen.add('${req.method} ${req.uri.path} ${req.uri.query}|${req.headers.value('prefer') ?? ''}|${req.headers.value('authorization') ?? ''}|${req.headers.value('apikey')}|$body');
        req.response.headers.contentType = ContentType.json;
        if (req.uri.path == '/auth/v1/token') {
          req.response.write(jsonEncode({'access_token': 'T${seen.length}', 'expires_in': 3600}));
        } else if (req.uri.path == '/rest/v1/app_members') {
          req.response.write(members);
        } else if (rejectOnce) {
          rejectOnce = false;
          req.response.statusCode = 401;
          req.response.write('{"message":"JWT expired"}');
        } else {
          req.response.statusCode = upsertCode;
          if (upsertCode >= 400) req.response.write('{"message":"nope"}');
        }
        await req.response.close();
      });
    });
    tearDown(() => server.close(force: true));

    SupabaseTransport make() => SupabaseTransport(
          SyncConfig(url: 'http://127.0.0.1:${server.port}', anonKey: 'ANON', email: 'e@x', password: 'pw'),
          allowInsecureLoopback: true,
        );

    test('signs in, sends merge/ignore preference and bearer token', () async {
      final t = make();
      await t.upsert('customers', [{'id': 'a'}], append: false);
      await t.upsert('payments', [{'id': 'b'}], append: true);
      final posts = seen.where((s) => s.startsWith('POST /rest')).toList();
      expect(posts[0], contains('on_conflict=id|resolution=merge-duplicates,return=minimal|Bearer T1|ANON|'));
      expect(posts[1], contains('resolution=ignore-duplicates'));
      expect(seen.where((s) => s.contains('/auth/v1/token')).length, 1); // token reused
    });

    test('an expired token triggers one re-login and a retry', () async {
      final t = make();
      await t.upsert('customers', [{'id': 'a'}], append: false);
      rejectOnce = true;
      await t.upsert('customers', [{'id': 'b'}], append: false);
      expect(seen.where((s) => s.contains('/auth/v1/token')).length, 2);
    });

    test('server rejection surfaces the message; plain http is refused', () async {
      upsertCode = 403;
      await expectLater(make().upsert('customers', [{'id': 'a'}], append: false),
          throwsA(isA<SyncException>().having((e) => e.message, 'm', contains('nope'))));
      final bad = SupabaseTransport(
          const SyncConfig(url: 'http://example.com', anonKey: 'k', email: 'e', password: 'p'));
      await expectLater(bad.check(), throwsA(isA<SyncException>()));
    });

    test('check() requires membership', () async {
      await make().check();
      members = '[]';
      await expectLater(make().check(), throwsA(isA<SyncException>()));
    });
  });
}
