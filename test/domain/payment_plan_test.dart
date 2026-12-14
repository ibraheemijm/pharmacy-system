import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/invoice_math.dart';
import 'package:pharmacy_system/domain/payment_plan.dart';

void main() {
  const lines = [LineInput(unitPrice: 500, quantityUnits: 2)]; // 1000

  test('exact cash', () {
    final p = checkPayment(lines: lines, cashTendered: 1000).plan!;
    expect([p.total, p.cash, p.bank, p.change, p.due], [1000, 1000, 0, 0, 0]);
  });

  test('change comes out of the cash that stays in the drawer', () {
    final p = checkPayment(lines: lines, cashTendered: 1500).plan!;
    expect([p.cash, p.change, p.due], [1000, 500, 0]);
  });

  test('discount reduces the total', () {
    final p = checkPayment(lines: lines, discount: 100, cashTendered: 900).plan!;
    expect([p.subtotal, p.discount, p.total, p.due], [1000, 100, 900, 0]);
    expect(checkPayment(lines: lines, discount: 1001, cashTendered: 0).error,
        isNotNull);
  });

  test('split cash and bank', () {
    final p = checkPayment(lines: lines, cashTendered: 400, bank: 600).plan!;
    expect([p.cash, p.bank, p.due, p.change], [400, 600, 0, 0]);
  });

  test('bank above the total is refused (no change from a transfer)', () {
    expect(checkPayment(lines: lines, bank: 1200).error, isNotNull);
  });

  test('credit needs a customer, a limit and room', () {
    expect(checkPayment(lines: lines, cashTendered: 400).error, contains('عميلاً'));
    expect(
      checkPayment(lines: lines, cashTendered: 400, customerId: 'c').error,
      contains('غير مسموح'),
    );
    expect(
      checkPayment(
        lines: lines,
        cashTendered: 400,
        customerId: 'c',
        customerCreditLimit: 1000,
        customerBalance: 500,
      ).error,
      contains('يتجاوز'),
    );
    final ok = checkPayment(
      lines: lines,
      cashTendered: 400,
      customerId: 'c',
      customerCreditLimit: 1000,
      customerBalance: 300,
    ).plan!;
    expect([ok.cash, ok.due, ok.customerId], [400, 600, 'c']);
  });

  test('full credit and edge cases', () {
    final p = checkPayment(
      lines: lines,
      customerId: 'c',
      customerCreditLimit: 5000,
    ).plan!;
    expect([p.cash, p.due], [0, 1000]);
    expect(checkPayment(lines: const []).error, isNotNull);
    expect(checkPayment(lines: lines, cashTendered: -1).error, isNotNull);
    expect(
      checkPayment(
              lines: const [LineInput(unitPrice: 0, quantityUnits: 1)])
          .error,
      contains('صفر'),
    );
  });
}
