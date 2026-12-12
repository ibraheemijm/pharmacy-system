import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/invoice_math.dart';

void main() {
  test('simple cash sale with change', () {
    final t = computeInvoice(
      lines: const [
        LineInput(unitPrice: 100, quantityUnits: 3),
        LineInput(unitPrice: 250, quantityUnits: 1),
      ],
      payments: [600],
    );
    expect(t.subtotal, 550);
    expect(t.total, 550);
    expect(t.paid, 600);
    expect(t.change, 50);
    expect(t.due, 0);
    expect(t.requiresCustomer, isFalse);
  });

  test('line and invoice discounts', () {
    final t = computeInvoice(
      lines: const [LineInput(unitPrice: 100, quantityUnits: 2, discount: 20)],
      invoiceDiscount: 30,
      payments: [150],
    );
    expect(t.subtotal, 200);
    expect(t.discountTotal, 50);
    expect(t.total, 150);
    expect(t.due, 0);
  });

  test('partial payment leaves credit due and needs a customer', () {
    final t = computeInvoice(
      lines: const [LineInput(unitPrice: 100, quantityUnits: 5)],
      payments: [200, 100],
    );
    expect(t.paid, 300);
    expect(t.due, 200);
    expect(t.change, 0);
    expect(t.requiresCustomer, isTrue);
  });

  test('no payment means fully on credit', () {
    final t = computeInvoice(
      lines: const [LineInput(unitPrice: 40, quantityUnits: 1)],
    );
    expect(t.due, 40);
  });

  test('invalid input is rejected', () {
    expect(() => computeInvoice(lines: const []), throwsArgumentError);
    expect(
      () => computeInvoice(
          lines: const [LineInput(unitPrice: 10, quantityUnits: 1)],
          invoiceDiscount: 11),
      throwsArgumentError,
    );
    expect(
      () => computeInvoice(lines: const [
        LineInput(unitPrice: 10, quantityUnits: 1, discount: 11)
      ]),
      throwsArgumentError,
    );
    expect(
      () => computeInvoice(
          lines: const [LineInput(unitPrice: 10, quantityUnits: 0)]),
      throwsArgumentError,
    );
    expect(
      () => computeInvoice(
          lines: const [LineInput(unitPrice: 10, quantityUnits: 1)],
          payments: [-5]),
      throwsArgumentError,
    );
  });

  test('percentDiscount rounds half up', () {
    expect(percentDiscount(1050, 10), 105);
    expect(percentDiscount(1005, 10), 101);
    expect(percentDiscount(0, 50), 0);
    expect(() => percentDiscount(100, 101), throwsArgumentError);
  });
}
