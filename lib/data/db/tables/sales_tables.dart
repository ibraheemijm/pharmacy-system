// ignore_for_file: recursive_getters
import 'package:drift/drift.dart';

import 'auth_tables.dart';
import 'base_columns.dart';
import 'catalog_tables.dart';
import 'inventory_tables.dart';
import 'party_tables.dart';

const invoiceStatuses = <String>['held', 'completed', 'void'];
const paymentMethods = <String>['cash', 'bank'];

/// A cashier shift. Sales are only allowed while a shift is open.
@DataClassName('Shift')
class Shifts extends Table with BaseColumns {
  TextColumn get userId => text().references(Users, #id)();
  DateTimeColumn get openedAt => dateTime()();
  DateTimeColumn get closedAt => dateTime().nullable()();

  /// All money columns are minor currency units (D-006).
  IntColumn get openingCash => integer().withDefault(const Constant(0))();
  IntColumn get expectedCash => integer().nullable()();
  IntColumn get countedCash => integer().nullable()();

  /// counted - expected (negative = shortage).
  IntColumn get difference => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('open'))();
  TextColumn get notes => text().nullable()();
}

@DataClassName('Invoice')
class Invoices extends Table with BaseColumns {
  TextColumn get invoiceNumber => text().unique()();
  TextColumn get shiftId => text().references(Shifts, #id)();
  TextColumn get customerId => text().nullable().references(Customers, #id)();
  TextColumn get status =>
      text().withDefault(const Constant('completed')).check(
            status.isIn(invoiceStatuses),
          )();
  IntColumn get subtotal => integer().withDefault(const Constant(0))();
  IntColumn get discountTotal => integer().withDefault(const Constant(0))();
  IntColumn get total => integer().withDefault(const Constant(0))();
  IntColumn get paidTotal => integer().withDefault(const Constant(0))();

  /// Unpaid part (آجل). Mirrored in customer_ledger when completed.
  IntColumn get dueAmount => integer().withDefault(const Constant(0))();
  DateTimeColumn get issuedAt => dateTime().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get createdBy => text().nullable().references(Users, #id)();

  /// JSON of the cart lines of a HELD invoice (product, unit, quantity).
  /// Held invoices have no batches yet (FEFO runs when the sale completes),
  /// so they cannot use `invoice_items` (D-027). Null for other statuses.
  TextColumn get heldPayload => text().nullable()();
}

@DataClassName('InvoiceItem')
class InvoiceItems extends Table with BaseColumns {
  TextColumn get invoiceId => text().references(Invoices, #id)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get batchId => text().references(Batches, #id)();

  /// Unit the cashier sold in (box/strip/pill) and its factor, frozen at sale time.
  TextColumn get unitName => text()();
  IntColumn get unitFactor => integer().check(unitFactor.isBiggerThanValue(0))();
  IntColumn get quantityUnits =>
      integer().check(quantityUnits.isBiggerThanValue(0))();

  /// quantityUnits * unitFactor.
  IntColumn get quantityBase => integer()();
  IntColumn get unitPrice => integer()();
  IntColumn get discount => integer().withDefault(const Constant(0))();
  IntColumn get lineTotal => integer()();

  /// Cost of goods for this line (D-016), used for real profit.
  IntColumn get costAmount => integer().withDefault(const Constant(0))();
}

/// Money in/out of the drawer or bank. Append-only (D-005): refunds are
/// negative rows. A payment either belongs to an invoice, or settles a
/// customer's old debt (invoiceId null, customerId set).
@DataClassName('Payment')
class Payments extends Table with AppendOnlyColumns {
  TextColumn get invoiceId => text().nullable().references(Invoices, #id)();
  TextColumn get customerId => text().nullable().references(Customers, #id)();
  TextColumn get shiftId => text().nullable().references(Shifts, #id)();
  TextColumn get method => text().check(method.isIn(paymentMethods))();
  IntColumn get amount => integer().check(amount.equals(0).not())();
  TextColumn get note => text().nullable()();
  TextColumn get createdBy => text().nullable().references(Users, #id)();
}

/// Customer return of sold goods. Append-only document.
@DataClassName('SalesReturn')
class SalesReturns extends Table with AppendOnlyColumns {
  TextColumn get invoiceId => text().references(Invoices, #id)();
  TextColumn get shiftId => text().nullable().references(Shifts, #id)();
  TextColumn get reason => text().nullable()();
  IntColumn get totalRefund => integer().withDefault(const Constant(0))();
  TextColumn get createdBy => text().nullable().references(Users, #id)();
}

/// Returned goods go back to the ORIGINAL batch with the original cost.
@DataClassName('SalesReturnItem')
class SalesReturnItems extends Table with AppendOnlyColumns {
  TextColumn get returnId => text().references(SalesReturns, #id)();
  TextColumn get invoiceItemId => text().references(InvoiceItems, #id)();
  TextColumn get batchId => text().references(Batches, #id)();
  TextColumn get productId => text().references(Products, #id)();
  IntColumn get quantityBase =>
      integer().check(quantityBase.isBiggerThanValue(0))();
  IntColumn get refundAmount => integer()();
  IntColumn get costAmount => integer().withDefault(const Constant(0))();
}
