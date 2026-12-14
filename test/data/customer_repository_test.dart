import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/customer_repository.dart';

void main() {
  late AppDatabase db;
  late CustomerRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = CustomerRepository(db);
  });
  tearDown(() => db.close());

  test('create, search by Arabic name variants and phone digits', () async {
    await repo.create(name: 'أحمد إبراهيم', phone: '٠٩١٢٣٤٥٦٧٨', creditLimit: 5000);
    await repo.create(name: 'سعاد');
    expect((await repo.search('احمد ابراهيم')).single.customer.name, 'أحمد إبراهيم');
    expect((await repo.search('0912')).single.customer.name, 'أحمد إبراهيم');
    expect(await repo.search(''), hasLength(2));
    expect(await repo.search('zzz'), isEmpty);
  });

  test('balance comes from the ledger', () async {
    final c = await repo.create(name: 'عميل', creditLimit: 1000);
    await db.into(db.customerLedger).insert(CustomerLedgerCompanion.insert(
        customerId: c.id, type: 'invoice', amount: 700));
    await db.into(db.customerLedger).insert(CustomerLedgerCompanion.insert(
        customerId: c.id, type: 'payment', amount: -200));
    expect((await repo.byId(c.id))!.balance, 500);
    expect((await repo.search('عميل')).single.balance, 500);
    expect(await repo.byId('nope'), isNull);
  });

  test('validation and audit', () async {
    expect(() => repo.create(name: ' '), throwsArgumentError);
    expect(() => repo.create(name: 'x', creditLimit: -1), throwsArgumentError);
    await repo.create(name: 'x');
    final actions = (await db.select(db.auditLog).get()).map((a) => a.action);
    expect(actions, contains('customer.create'));
  });
}
