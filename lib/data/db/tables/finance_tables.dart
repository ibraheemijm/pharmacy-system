// ignore_for_file: recursive_getters
import 'package:drift/drift.dart';

import 'auth_tables.dart';
import 'base_columns.dart';
import 'inventory_tables.dart';
import 'catalog_tables.dart';
import 'party_tables.dart';
import 'sales_tables.dart';

/// Drawer expenses (can be voided with soft delete).
@DataClassName('Expense')
class Expenses extends Table with BaseColumns {
  TextColumn get shiftId => text().nullable().references(Shifts, #id)();
  TextColumn get category => text()();
  IntColumn get amount => integer().check(amount.isBiggerThanValue(0))();
  TextColumn get note => text().nullable()();
  TextColumn get createdBy => text().nullable().references(Users, #id)();
}

const ledgerTypes = <String>['invoice', 'payment', 'return', 'adjust'];

/// Customer debt ledger. amount > 0 increases what the customer owes us
/// (credit sale), amount < 0 decreases it (payment, return).
/// Balance = SUM(amount). Append-only.
@DataClassName('CustomerLedgerEntry')
class CustomerLedger extends Table with AppendOnlyColumns {
  TextColumn get customerId => text().references(Customers, #id)();
  TextColumn get type => text().check(type.isIn(ledgerTypes))();
  IntColumn get amount => integer().check(amount.equals(0).not())();
  TextColumn get refType => text().nullable()();
  TextColumn get refId => text().nullable()();
  TextColumn get note => text().nullable()();
}

/// Supplier debt ledger. amount > 0 increases what WE owe the supplier
/// (purchase on credit), amount < 0 decreases it (payment, supplier return).
@DataClassName('SupplierLedgerEntry')
class SupplierLedger extends Table with AppendOnlyColumns {
  TextColumn get supplierId => text().references(Suppliers, #id)();
  TextColumn get type => text().check(type.isIn(ledgerTypes))();
  IntColumn get amount => integer().check(amount.equals(0).not())();
  TextColumn get refType => text().nullable()();
  TextColumn get refId => text().nullable()();
  TextColumn get note => text().nullable()();
}

/// Goods returned to a supplier (e.g. expired). Append-only document.
@DataClassName('SupplierReturn')
class SupplierReturns extends Table with AppendOnlyColumns {
  TextColumn get supplierId => text().references(Suppliers, #id)();
  TextColumn get reason => text().nullable()();
  IntColumn get totalAmount => integer().withDefault(const Constant(0))();
  TextColumn get createdBy => text().nullable().references(Users, #id)();
}

@DataClassName('SupplierReturnItem')
class SupplierReturnItems extends Table with AppendOnlyColumns {
  TextColumn get returnId => text().references(SupplierReturns, #id)();
  TextColumn get batchId => text().references(Batches, #id)();
  TextColumn get productId => text().references(Products, #id)();
  IntColumn get quantityBase =>
      integer().check(quantityBase.isBiggerThanValue(0))();
  IntColumn get amount => integer()();
}
