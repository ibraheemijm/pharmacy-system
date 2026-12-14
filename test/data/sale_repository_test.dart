import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/auth_repository.dart';
import 'package:pharmacy_system/data/repositories/sale_repository.dart';
import 'package:pharmacy_system/data/repositories/shift_repository.dart';
import 'package:pharmacy_system/domain/permissions.dart';

void main() {
  late AppDatabase db;
  late SaleRepository sales;
  late ShiftRepository shifts;
  late User user;
  late Shift shift;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final auth = AuthRepository(db);
    await auth.seedDefaults();
    user = await auth.createUser(
        username: 'sara', displayName: 'sara', pin: '1357', roleName: roleCashier);
    sales = SaleRepository(db);
    shifts = ShiftRepository(db);
    shift = await shifts.openShift(userId: user.id, openingCash: 0);
  });
  tearDown(() => db.close());

  const lines = [
    HeldLine(productId: 'p1', unitId: 'u1', quantity: 2),
    HeldLine(productId: 'p2', unitId: 'u2', quantity: 1),
  ];

  Future<HeldInvoice> hold({int total = 1700}) => sales.hold(
      shiftId: shift.id, userId: user.id, lines: lines, estimatedTotal: total);

  test('hold stores the cart without touching stock', () async {
    final h = await hold();
    expect(h.number, startsWith('H-'));
    expect(h.lines.map((l) => l.quantity), [2, 1]);
    expect(await db.select(db.stockMovements).get(), isEmpty);
    final row = await db.select(db.invoices).getSingle();
    expect(row.status, 'held');
    expect(row.total, 1700);
  });

  test('listHeld returns newest first and round-trips the lines', () async {
    final a = await hold(total: 1);
    final b = await hold(total: 2);
    final list = await sales.listHeld(shift.id);
    expect(list.map((h) => h.id), containsAll([a.id, b.id]));
    expect(list, hasLength(2));
    expect(list.first.lines.first.productId, 'p1');
    expect(list.first.lines.first.unitId, 'u1');
  });

  test('held invoices block closing the shift until resumed', () async {
    final h = await hold();
    await expectLater(
      shifts.closeShift(
          shiftId: shift.id, countedCash: 0, closedByUserId: user.id),
      throwsA(isA<HeldInvoicesException>()),
    );
    final back = await sales.resume(h.id, userId: user.id);
    expect(back.lines, hasLength(2));
    expect(await sales.listHeld(shift.id), isEmpty);
    await shifts.closeShift(
        shiftId: shift.id, countedCash: 0, closedByUserId: user.id);
  });

  test('discard removes it; a second take fails', () async {
    final h = await hold();
    await sales.discard(h.id, userId: user.id);
    expect(await sales.listHeld(shift.id), isEmpty);
    await expectLater(sales.resume(h.id), throwsStateError);
    final actions =
        (await db.select(db.auditLog).get()).map((a) => a.action);
    expect(actions,
        containsAll(['invoice.hold', 'invoice.discard_held']));
  });

  test('validation: empty cart, closed shift', () async {
    expect(
      () => sales.hold(
          shiftId: shift.id, userId: user.id, lines: const [], estimatedTotal: 0),
      throwsArgumentError,
    );
    await shifts.closeShift(
        shiftId: shift.id, countedCash: 0, closedByUserId: user.id);
    await expectLater(hold(), throwsA(isA<ShiftNotOpenException>()));
  });
}
