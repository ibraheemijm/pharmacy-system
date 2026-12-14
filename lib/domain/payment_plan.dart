import 'invoice_math.dart';

/// What the cashier agreed with the customer for one invoice (P4-06).
/// Everything is whole pounds (D-021).
class PaymentPlan {
  const PaymentPlan({
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.cash,
    required this.bank,
    required this.change,
    required this.due,
    this.customerId,
  });

  final int subtotal;

  /// Invoice-level discount (line discounts are not used yet).
  final int discount;
  final int total;

  /// Cash that STAYS in the drawer: tendered cash minus the change given.
  final int cash;
  final int bank;

  /// Cash handed back to the customer.
  final int change;

  /// Unpaid remainder (آجل); needs a customer.
  final int due;
  final String? customerId;
}

class PaymentCheck {
  const PaymentCheck.ok(PaymentPlan this.plan) : error = null;
  const PaymentCheck.fail(String this.error) : plan = null;

  final PaymentPlan? plan;

  /// Arabic message for the cashier; null when [plan] is valid.
  final String? error;
}

/// Validates payment input and builds the plan.
///
/// [cashTendered] is what the customer handed over in cash (may exceed what
/// is owed: the excess is [PaymentPlan.change]). [bank] is a transfer/card
/// amount and can never exceed what is owed. When something is still unpaid
/// it becomes credit, which needs a customer with enough credit room.
PaymentCheck checkPayment({
  required List<LineInput> lines,
  int discount = 0,
  int cashTendered = 0,
  int bank = 0,
  String? customerId,
  int customerCreditLimit = 0,
  int customerBalance = 0,
}) {
  if (lines.isEmpty) return const PaymentCheck.fail('السلة فارغة');
  if (discount < 0 || cashTendered < 0 || bank < 0) {
    return const PaymentCheck.fail('المبالغ لا يمكن أن تكون سالبة');
  }
  final InvoiceTotals t;
  try {
    t = computeInvoice(
      lines: lines,
      invoiceDiscount: discount,
      payments: [cashTendered, bank],
    );
  } on ArgumentError {
    return const PaymentCheck.fail('الخصم أكبر من قيمة الفاتورة');
  }
  if (t.total <= 0) return const PaymentCheck.fail('إجمالي الفاتورة صفر');
  if (bank > t.total) {
    return const PaymentCheck.fail('مبلغ البنك أكبر من الإجمالي');
  }
  if (t.due > 0) {
    if (customerId == null) {
      return PaymentCheck.fail('المتبقي ${t.due} آجل: اختر عميلاً');
    }
    if (customerCreditLimit <= 0) {
      return const PaymentCheck.fail('هذا العميل غير مسموح له بالآجل');
    }
    if (customerBalance + t.due > customerCreditLimit) {
      return const PaymentCheck.fail('الآجل يتجاوز حد ائتمان العميل');
    }
  }
  return PaymentCheck.ok(PaymentPlan(
    subtotal: t.subtotal,
    discount: discount,
    total: t.total,
    cash: cashTendered - t.change,
    bank: bank,
    change: t.change,
    due: t.due,
    customerId: customerId,
  ));
}
