import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/services/sync_service.dart';

import 'fake_cloud.dart';

void main() {
  late FakeCloud cloud;
  late AppDatabase a;
  late AppDatabase b;
  late SyncService sa;
  late SyncService sb;

  setUp(() {
    cloud = FakeCloud();
    a = AppDatabase(NativeDatabase.memory());
    b = AppDatabase(NativeDatabase.memory());
    sa = SyncService(a, cloud.device(), chunk: 2, pullChunk: 2);
    sb = SyncService(b, cloud.device(), chunk: 2, pullChunk: 2);
  });
  tearDown(() async {
    await a.close();
    await b.close();
  });

  Future<String?> supplierName(AppDatabase db, String id) async =>
      (await (db.select(db.suppliers)..where((t) => t.id.equals(id))).getSingleOrNull())?.name;

  Future<int> outboxPending(AppDatabase db) async => (await db
          .customSelect('SELECT COUNT(*) AS n FROM sync_outbox WHERE synced_at IS NULL')
          .getSingle())
      .read<int>('n');

  test('a second device receives everything, in pages, with no echo back', () async {
    for (var i = 0; i < 5; i++) {
      await a.into(a.suppliers).insert(SuppliersCompanion.insert(id: Value('s$i'), name: 'S$i'));
    }
    await a.into(a.customers).insert(CustomersCompanion.insert(id: const Value('c1'), name: 'C'));
    await a.into(a.customerLedger).insert(CustomerLedgerCompanion.insert(
        id: const Value('l1'), customerId: 'c1', type: 'invoice', amount: 70));
    expect((await sa.syncOnce()).ok, isTrue);

    final r = await sb.syncOnce();
    expect(r.ok, isTrue);
    expect(r.pulled, 7);
    for (var i = 0; i < 5; i++) {
      expect(await supplierName(b, 's$i'), 'S$i');
    }
    expect(await b.customerBalance('c1'), 70);
    expect(await outboxPending(b), 0, reason: 'pulled data must not be queued for upload');
    expect(r.uploaded, 0);

    // second pull is a no-op thanks to the cursor
    expect((await sb.pullAll()).pulled, 0);
  });

  test('edits flow both ways; the newer edit wins', () async {
    await a.into(a.suppliers).insert(SuppliersCompanion.insert(id: const Value('s1'), name: 'v1'));
    await sa.syncOnce();
    await sb.syncOnce();

    // B edits later (updated_at in the future relative to A's row)
    await (b.update(b.suppliers)..where((t) => t.id.equals('s1'))).write(SuppliersCompanion(
        name: const Value('from-B'), updatedAt: Value(DateTime.now().toUtc().add(const Duration(minutes: 5)))));
    await sb.syncOnce();
    await sa.syncOnce();
    expect(await supplierName(a, 's1'), 'from-B');

    // A makes an older edit: cloud keeps B's version and A re-adopts it
    await (a.update(a.suppliers)..where((t) => t.id.equals('s1'))).write(SuppliersCompanion(
        name: const Value('stale-A'), updatedAt: Value(DateTime.now().toUtc().subtract(const Duration(hours: 1)))));
    await sa.syncOnce();
    await sb.syncOnce();
    expect(await supplierName(b, 's1'), 'from-B');
  });

  test('a pending local edit newer than the cloud is not overwritten by the pull', () async {
    await a.into(a.suppliers).insert(SuppliersCompanion.insert(id: const Value('s1'), name: 'v1'));
    await sa.syncOnce();
    await sb.syncOnce();
    await (b.update(b.suppliers)..where((t) => t.id.equals('s1'))).write(SuppliersCompanion(
        name: const Value('b-newer'), updatedAt: Value(DateTime.now().toUtc().add(const Duration(minutes: 10)))));
    await (a.update(a.suppliers)..where((t) => t.id.equals('s1'))).write(SuppliersCompanion(
        name: const Value('a-mid'), updatedAt: Value(DateTime.now().toUtc().add(const Duration(minutes: 1)))));
    await sa.syncOnce(); // cloud now a-mid
    await sb.syncOnce(); // B is newer: keeps b-newer and uploads it
    expect(await supplierName(b, 's1'), 'b-newer');
    await sa.syncOnce();
    expect(await supplierName(a, 's1'), 'b-newer');
  });

  test('an outage during upload loses nothing; the next round completes', () async {
    await a.into(a.customers).insert(CustomersCompanion.insert(id: const Value('c1'), name: 'C'));
    await a.into(a.customerLedger).insert(CustomerLedgerCompanion.insert(
        id: const Value('l1'), customerId: 'c1', type: 'invoice', amount: 5));
    cloud.failUploadOn = 'customer_ledger';
    final r = await sa.syncOnce();
    expect(r.ok, isFalse);
    await sb.syncOnce();
    expect(await b.customerBalance('c1'), 0); // ledger not there yet, customer is
    cloud.failUploadOn = null;
    expect((await sa.syncOnce()).ok, isTrue);
    await sb.syncOnce();
    expect(await b.customerBalance('c1'), 5);
  });

  test('uploading the same append-only row twice never duplicates it', () async {
    await a.into(a.customers).insert(CustomersCompanion.insert(id: const Value('c1'), name: 'C'));
    await a.into(a.customerLedger).insert(CustomerLedgerCompanion.insert(
        id: const Value('l1'), customerId: 'c1', type: 'invoice', amount: 5));
    await sa.syncOnce();
    // simulate a lost acknowledgement: queue the same row again
    await a.customStatement(
        "INSERT INTO sync_outbox (id, created_at, target_table, row_id) VALUES ('x', 0, 'customer_ledger', 'l1')");
    await sa.syncOnce();
    await sb.syncOnce();
    expect(await b.customerBalance('c1'), 5);
    expect(cloud.tables['customer_ledger']!.length, 1);
  });

  test('users arrive without PIN secrets and cannot log in until a PIN is set', () async {
    await a.into(a.roles).insert(RolesCompanion.insert(id: const Value('r1'), name: 'owner'));
    await a.into(a.users).insert(UsersCompanion.insert(
        id: const Value('u1'), username: 'ali', displayName: 'Ali', pinHash: 'H', pinSalt: 'S', roleId: 'r1'));
    await sa.syncOnce();
    await sb.syncOnce();
    final u = await (b.select(b.users)..where((t) => t.id.equals('u1'))).getSingle();
    expect(u.username, 'ali');
    expect(u.pinHash, '');
    expect(u.isActive, isTrue);
  });

  test('default roles created independently on two devices converge on one id', () async {
    await a.into(a.roles).insert(RolesCompanion.insert(id: const Value('role-a'), name: 'owner'));
    await a.into(a.permissions).insert(PermissionsCompanion.insert(code: 'x'), mode: InsertMode.insertOrIgnore);
    await b.into(b.roles).insert(RolesCompanion.insert(id: const Value('role-b'), name: 'owner'));
    await b.into(b.permissions).insert(PermissionsCompanion.insert(code: 'x'), mode: InsertMode.insertOrIgnore);
    await b.into(b.rolePermissions).insert(RolePermissionsCompanion.insert(roleId: 'role-b', permissionCode: 'x'));
    await b.into(b.users).insert(UsersCompanion.insert(
        id: const Value('ub'), username: 'bob', displayName: 'Bob', pinHash: 'H', pinSalt: 'S', roleId: 'role-b'));

    expect((await sa.syncOnce()).ok, isTrue); // A is first: role-a is in the cloud
    final r = await sb.syncOnce();
    expect(r.ok, isTrue, reason: r.error);

    final roles = await b.select(b.roles).get();
    expect(roles.map((x) => x.id), ['role-a']);
    expect((await b.select(b.rolePermissions).get()).single.roleId, 'role-a');
    expect((await (b.select(b.users)..where((t) => t.id.equals('ub'))).getSingle()).roleId, 'role-a');
    expect(cloud.row('users', 'ub')!['role_id'], 'role-a');
  });

  test('a row that cannot be applied is reported and the cursor stays put', () async {
    // cloud row referencing a parent that does not exist locally or in the cloud
    cloud.tables['customer_ledger'] = {
      'bad': {
        'id': 'bad',
        'created_at': '2026-01-01T00:00:00Z',
        'customer_id': 'ghost',
        'type': 'invoice',
        'amount': 1,
        'server_updated_at': '2026-01-01T00:00:01.000Z',
      },
    };
    final r = await sb.pullAll();
    expect(r.ok, isFalse);
    expect(r.error, contains('customer_ledger'));
    expect(await b.customerBalance('ghost'), 0);
  });
}
