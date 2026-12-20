import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<Shift> openShift() async {
    final role = await db
        .into(db.roles)
        .insertReturning(RolesCompanion.insert(name: 'cashier'));
    final user = await db.into(db.users).insertReturning(UsersCompanion.insert(
          username: 'u',
          displayName: 'U',
          pinHash: 'h',
          pinSalt: 's',
          roleId: role.id,
        ));
    return db.into(db.shifts).insertReturning(ShiftsCompanion.insert(
          userId: user.id,
          openedAt: DateTime.utc(2026, 12, 12, 8),
          openingCash: const Value(5000),
        ));
  }

  test('full sale: invoice, item, payment', () async {
    final shift = await openShift();
    final p = await db
        .into(db.products)
        .insertReturning(ProductsCompanion.insert(name: 'Panadol'));
    final b = await db.into(db.batches).insertReturning(BatchesCompanion.insert(
          productId: p.id,
          batchNumber: 'B1',
          expiryDate: DateTime.utc(2028, 1, 1),
          costTotal: 1000,
          qtyReceivedBase: 100,
        ));
    final inv = await db.into(db.invoices).insertReturning(
          InvoicesCompanion.insert(
            invoiceNumber: 'INV-1',
            shiftId: shift.id,
            total: const Value(300),
            paidTotal: const Value(300),
          ),
        );
    final item = await db.into(db.invoiceItems).insertReturning(
          InvoiceItemsCompanion.insert(
            invoiceId: inv.id,
            productId: p.id,
            batchId: b.id,
            unitName: 'strip',
            unitFactor: 10,
            quantityUnits: 3,
            quantityBase: 30,
            unitPrice: 100,
            lineTotal: 300,
          ),
        );
    await db.into(db.payments).insert(PaymentsCompanion.insert(
          invoiceId: Value(inv.id),
          shiftId: Value(shift.id),
          method: 'cash',
          amount: 300,
        ));
    expect(inv.status, 'completed');
    expect(item.quantityBase, 30);
    expect(shift.status, 'open');
  });

  test('invoice number is unique and status is validated', () async {
    final shift = await openShift();
    await db.into(db.invoices).insert(
        InvoicesCompanion.insert(invoiceNumber: 'A', shiftId: shift.id));
    await expectLater(
      db.into(db.invoices).insert(
          InvoicesCompanion.insert(invoiceNumber: 'A', shiftId: shift.id)),
      throwsA(anything),
    );
    await expectLater(
      db.into(db.invoices).insert(InvoicesCompanion.insert(
            invoiceNumber: 'B',
            shiftId: shift.id,
            status: const Value('weird'),
          )),
      throwsA(anything),
    );
  });

  test('payment method validated', () async {
    await expectLater(
      db
          .into(db.payments)
          .insert(PaymentsCompanion.insert(method: 'barter', amount: 10)),
      throwsA(anything),
    );
  });

  test('customer balance from ledger (credit sale then payment)', () async {
    final c = await db
        .into(db.customers)
        .insertReturning(CustomersCompanion.insert(name: 'C'));
    await db.into(db.customerLedger).insert(CustomerLedgerCompanion.insert(
        customerId: c.id, type: 'invoice', amount: 500));
    await db.into(db.customerLedger).insert(CustomerLedgerCompanion.insert(
        customerId: c.id, type: 'payment', amount: -200));
    expect(await db.customerBalance(c.id), 300);
  });

  test('supplier balance from ledger', () async {
    final s = await db
        .into(db.suppliers)
        .insertReturning(SuppliersCompanion.insert(name: 'S'));
    await db.into(db.supplierLedger).insert(SupplierLedgerCompanion.insert(
        supplierId: s.id, type: 'invoice', amount: 1000));
    await db.into(db.supplierLedger).insert(SupplierLedgerCompanion.insert(
        supplierId: s.id, type: 'payment', amount: -400));
    expect(await db.supplierBalance(s.id), 600);
  });

  test('expense amount must be positive', () async {
    await expectLater(
      db
          .into(db.expenses)
          .insert(ExpensesCompanion.insert(category: 'tea', amount: 0)),
      throwsA(anything),
    );
  });

  test('audit log and outbox accept rows', () async {
    await db
        .into(db.auditLog)
        .insert(AuditLogCompanion.insert(action: 'shift.open'));
    await db.into(db.syncOutbox).insert(
        SyncOutboxCompanion.insert(targetTable: 'invoices', rowId: 'x'));
    final box = await (db.select(db.syncOutbox)
          ..where((t) => t.targetTable.equals('invoices')))
        .get();
    expect(box.single.attempts, 0);
    expect(box.single.syncedAt, isNull);
  });
}
