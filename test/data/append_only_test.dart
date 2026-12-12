import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('ledger rows cannot be updated or deleted (D-005)', () async {
    final c = await db
        .into(db.customers)
        .insertReturning(CustomersCompanion.insert(name: 'C'));
    await db.into(db.customerLedger).insert(CustomerLedgerCompanion.insert(
        customerId: c.id, type: 'invoice', amount: 100));

    await expectLater(
      db.customStatement('UPDATE customer_ledger SET amount = 1'),
      throwsA(anything),
    );
    await expectLater(
      db.customStatement('DELETE FROM customer_ledger'),
      throwsA(anything),
    );
    expect(await db.customerBalance(c.id), 100);
  });

  test('stock movements and audit log are append-only too', () async {
    await db
        .into(db.auditLog)
        .insert(AuditLogCompanion.insert(action: 'login'));
    await expectLater(
      db.customStatement('DELETE FROM audit_log'),
      throwsA(anything),
    );
    await expectLater(
      db.customStatement("UPDATE stock_movements SET note = 'x'"),
      throwsA(anything),
    );
  });

  test('syncable tables use soft delete columns', () async {
    final p = await db
        .into(db.products)
        .insertReturning(ProductsCompanion.insert(name: 'A'));
    expect(p.deletedAt, isNull);
    await db.customUpdate(
      'UPDATE products SET deleted_at = ? WHERE id = ?',
      variables: [Variable<int>(1), Variable<String>(p.id)],
      updates: {db.products},
    );
    final again = await (db.select(db.products)
          ..where((t) => t.id.equals(p.id)))
        .getSingle();
    expect(again.deletedAt, isNotNull);
  });
}
