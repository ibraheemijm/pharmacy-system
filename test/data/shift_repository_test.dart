import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/expense_repository.dart';
import 'package:pharmacy_system/data/repositories/shift_repository.dart';
import 'package:pharmacy_system/domain/shift_math.dart';

void main() {
  late AppDatabase db;
  late DateTime now;
  late ShiftRepository shifts;
  late ExpenseRepository expenses;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime.utc(2026, 12, 12, 8);
    shifts = ShiftRepository(db, clock: () => now);
    expenses = ExpenseRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  Future<String> makeUser(String name) async {
    final role = await (db.select(db.roles)
              ..where((r) => r.name.equals('cashier')))
            .getSingleOrNull() ??
        await db
            .into(db.roles)
            .insertReturning(RolesCompanion.insert(name: 'cashier'));
    final u = await db.into(db.users).insertReturning(UsersCompanion.insert(
          username: name,
          displayName: name,
          pinHash: 'h',
          pinSalt: 's',
          roleId: role.id,
        ));
    return u.id;
  }

  Future<void> pay(String shiftId, String method, int amount) =>
      db.into(db.payments).insert(PaymentsCompanion.insert(
            method: method,
            amount: amount,
            shiftId: Value(shiftId),
          ));

  test('no shift until opened; requireOpenShift throws', () async {
    final uid = await makeUser('a');
    expect(await shifts.currentShift(uid), isNull);
    await expectLater(shifts.requireOpenShift(uid),
        throwsA(isA<NoOpenShiftException>()));
  });

  test('open shift, then currentShift and requireOpenShift find it', () async {
    final uid = await makeUser('a');
    final shift = await shifts.openShift(userId: uid, openingCash: 5000);
    expect(shift.status, 'open');
    expect(shift.openingCash, 5000);
    expect((await shifts.currentShift(uid))!.id, shift.id);
    expect((await shifts.requireOpenShift(uid)).id, shift.id);
  });

  test('a user cannot open a second shift; another user can', () async {
    final a = await makeUser('a');
    final b = await makeUser('b');
    await shifts.openShift(userId: a, openingCash: 0);
    await expectLater(shifts.openShift(userId: a, openingCash: 0),
        throwsA(isA<ShiftAlreadyOpenException>()));
    expect(await shifts.openShift(userId: b, openingCash: 100), isNotNull);
  });

  test('negative opening cash is rejected', () async {
    final uid = await makeUser('a');
    expect(() => shifts.openShift(userId: uid, openingCash: -1),
        throwsArgumentError);
  });

  test('figures come from payments, expenses and invoices', () async {
    final uid = await makeUser('a');
    final shift = await shifts.openShift(userId: uid, openingCash: 1000);
    await pay(shift.id, 'cash', 300);
    await pay(shift.id, 'cash', 200);
    await pay(shift.id, 'bank', 500);
    await pay(shift.id, 'cash', -50); // refund
    await expenses.add(
        shiftId: shift.id, category: 'مواصلات', amount: 100, userId: uid);
    await db.into(db.invoices).insert(InvoicesCompanion.insert(
        invoiceNumber: 'A1', shiftId: shift.id, total: const Value(500)));
    await db.into(db.invoices).insert(InvoicesCompanion.insert(
        invoiceNumber: 'A2', shiftId: shift.id, total: const Value(300)));
    await db.into(db.invoices).insert(InvoicesCompanion.insert(
          invoiceNumber: 'H1',
          shiftId: shift.id,
          total: const Value(999),
          status: const Value('held'),
        ));

    final f = await shifts.figures(shift.id);
    expect(f.openingCash, 1000);
    expect(f.cashReceived, 500);
    expect(f.cashRefunded, 50);
    expect(f.expenses, 100);
    expect(f.bankNet, 500);
    expect(f.salesCount, 2);
    expect(f.salesTotal, 800);
    expect(f.expectedCash, 1350);
  });

  test('payments of another shift are not counted', () async {
    final a = await makeUser('a');
    final b = await makeUser('b');
    final s1 = await shifts.openShift(userId: a, openingCash: 0);
    final s2 = await shifts.openShift(userId: b, openingCash: 0);
    await pay(s1.id, 'cash', 100);
    await pay(s2.id, 'cash', 700);
    expect((await shifts.figures(s1.id)).cashReceived, 100);
    expect((await shifts.figures(s2.id)).cashReceived, 700);
  });

  test('close with a shortage stores the reconciliation', () async {
    final uid = await makeUser('a');
    final shift = await shifts.openShift(userId: uid, openingCash: 1000);
    await pay(shift.id, 'cash', 500);
    await pay(shift.id, 'cash', -50);
    await expenses.add(
        shiftId: shift.id, category: 'نظافة', amount: 100, userId: uid);

    now = now.add(const Duration(hours: 8));
    final closing = await shifts.closeShift(
      shiftId: shift.id,
      countedCash: 1300,
      closedByUserId: uid,
      notes: '  ناقص ورقة  ',
    );
    expect(closing.summary.expectedCash, 1350);
    expect(closing.summary.difference, -50);
    expect(closing.summary.outcome, ShiftOutcome.shortage);

    final saved = closing.shift;
    expect(saved.status, 'closed');
    expect(saved.expectedCash, 1350);
    expect(saved.countedCash, 1300);
    expect(saved.difference, -50);
    expect(saved.closedAt, isNotNull);
    expect(saved.notes, 'ناقص ورقة');
    expect(await shifts.currentShift(uid), isNull);
  });

  test('close balanced and surplus', () async {
    final uid = await makeUser('a');
    final s1 = await shifts.openShift(userId: uid, openingCash: 100);
    final c1 = await shifts.closeShift(
        shiftId: s1.id, countedCash: 100, closedByUserId: uid);
    expect(c1.summary.outcome, ShiftOutcome.balanced);

    final s2 = await shifts.openShift(userId: uid, openingCash: 100);
    final c2 = await shifts.closeShift(
        shiftId: s2.id, countedCash: 130, closedByUserId: uid);
    expect(c2.summary.outcome, ShiftOutcome.surplus);
    expect(c2.summary.difference, 30);
  });

  test('cannot close twice; can open a new shift afterwards', () async {
    final uid = await makeUser('a');
    final s = await shifts.openShift(userId: uid, openingCash: 0);
    await shifts.closeShift(shiftId: s.id, countedCash: 0, closedByUserId: uid);
    await expectLater(
      shifts.closeShift(shiftId: s.id, countedCash: 0, closedByUserId: uid),
      throwsA(isA<ShiftNotOpenException>()),
    );
    expect(await shifts.openShift(userId: uid, openingCash: 10), isNotNull);
  });

  test('held invoices block closing; completing them allows it', () async {
    final uid = await makeUser('a');
    final s = await shifts.openShift(userId: uid, openingCash: 0);
    final held = await db.into(db.invoices).insertReturning(
          InvoicesCompanion.insert(
            invoiceNumber: 'H1',
            shiftId: s.id,
            status: const Value('held'),
          ),
        );
    expect(await shifts.heldInvoiceCount(s.id), 1);
    await expectLater(
      shifts.closeShift(shiftId: s.id, countedCash: 0, closedByUserId: uid),
      throwsA(isA<HeldInvoicesException>()),
    );
    expect((await shifts.currentShift(uid))!.status, 'open');

    await (db.update(db.invoices)..where((i) => i.id.equals(held.id)))
        .write(const InvoicesCompanion(status: Value('void')));
    final closing = await shifts.closeShift(
        shiftId: s.id, countedCash: 0, closedByUserId: uid);
    expect(closing.shift.status, 'closed');
  });

  test('negative counted cash is rejected and the shift stays open', () async {
    final uid = await makeUser('a');
    final s = await shifts.openShift(userId: uid, openingCash: 0);
    await expectLater(
      shifts.closeShift(shiftId: s.id, countedCash: -1, closedByUserId: uid),
      throwsArgumentError,
    );
    expect((await shifts.currentShift(uid))!.status, 'open');
  });

  test('expenses: validation, listing and soft void', () async {
    final uid = await makeUser('a');
    final s = await shifts.openShift(userId: uid, openingCash: 0);
    expect(
      () => expenses.add(
          shiftId: s.id, category: 'x', amount: 0, userId: uid),
      throwsArgumentError,
    );
    expect(
      () => expenses.add(
          shiftId: s.id, category: '  ', amount: 5, userId: uid),
      throwsArgumentError,
    );
    final e1 = await expenses.add(
        shiftId: s.id, category: 'ضيافة', amount: 40, userId: uid, note: 'شاي');
    await expenses.add(
        shiftId: s.id, category: 'نظافة', amount: 60, userId: uid);
    expect((await expenses.forShift(s.id)).length, 2);
    expect((await shifts.figures(s.id)).expenses, 100);

    await expenses.voidExpense(expenseId: e1.id, userId: uid);
    expect((await expenses.forShift(s.id)).map((e) => e.category), ['نظافة']);
    expect((await shifts.figures(s.id)).expenses, 60);
    // soft delete: the row still exists
    expect((await db.select(db.expenses).get()).length, 2);
  });

  test('expenses need an open shift', () async {
    final uid = await makeUser('a');
    final s = await shifts.openShift(userId: uid, openingCash: 0);
    final e = await expenses.add(
        shiftId: s.id, category: 'نظافة', amount: 10, userId: uid);
    await shifts.closeShift(shiftId: s.id, countedCash: 0, closedByUserId: uid);
    await expectLater(
      expenses.add(shiftId: s.id, category: 'x', amount: 5, userId: uid),
      throwsA(isA<ShiftNotOpenException>()),
    );
    await expectLater(
      expenses.voidExpense(expenseId: e.id, userId: uid),
      throwsA(isA<ShiftNotOpenException>()),
    );
  });

  test('shift and expense actions are audited', () async {
    final uid = await makeUser('a');
    final s = await shifts.openShift(userId: uid, openingCash: 0);
    final e = await expenses.add(
        shiftId: s.id, category: 'نظافة', amount: 10, userId: uid);
    await expenses.voidExpense(expenseId: e.id, userId: uid);
    await shifts.closeShift(shiftId: s.id, countedCash: 0, closedByUserId: uid);
    final actions =
        (await db.select(db.auditLog).get()).map((a) => a.action).toList();
    expect(
      actions,
      containsAll(
          ['shift.open', 'expense.create', 'expense.void', 'shift.close']),
    );
  });

  test('closing with a negative counted amount is refused and the shift stays open', () async {
    final u = await makeUser('neg');
    final shift = await shifts.openShift(userId: u, openingCash: 100);
    expect(
      () => shifts.closeShift(shiftId: shift.id, countedCash: -1, closedByUserId: u),
      throwsArgumentError,
    );
    expect((await shifts.currentShift(u))!.id, shift.id);
  });
}
