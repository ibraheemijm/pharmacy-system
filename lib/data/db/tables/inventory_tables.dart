import 'package:drift/drift.dart';

import 'auth_tables.dart';
import 'base_columns.dart';
import 'catalog_tables.dart';
import 'party_tables.dart';

/// Allowed `stock_movements.type` values.
/// Positive quantity: purchase, return (customer), count (found), adjust(+).
/// Negative quantity: sale, damage, expiry_writeoff, supplier_return, count (missing), adjust(-).
const movementTypes = <String>[
  'purchase',
  'sale',
  'return',
  'supplier_return',
  'damage',
  'expiry_writeoff',
  'count',
  'adjust',
];

class Purchases extends Table with BaseColumns {
  TextColumn get supplierId => text().references(Suppliers, #id)();
  TextColumn get invoiceNumber => text().nullable()();
  DateTimeColumn get purchaseDate => dateTime()();

  /// Minor currency units (D-006).
  IntColumn get totalCost => integer().withDefault(const Constant(0))();
  IntColumn get paidAmount => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withDefault(const Constant('received'))();
  TextColumn get notes => text().nullable()();
  TextColumn get createdBy => text().nullable().references(Users, #id)();
}

/// One received shipment of one product (D-009 FEFO works on these rows).
///
/// Cost is kept as a total for the whole received quantity so that cost of
/// goods for any partial sale is `costTotal * qty / qtyReceivedBase` with no
/// precision lost on per-pill prices (D-016).
class Batches extends Table with BaseColumns {
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get supplierId => text().nullable().references(Suppliers, #id)();
  TextColumn get purchaseId => text().nullable().references(Purchases, #id)();
  TextColumn get batchNumber => text()();
  DateTimeColumn get expiryDate => dateTime()();
  IntColumn get costTotal => integer()();
  // ignore: recursive_getters
  IntColumn get qtyReceivedBase =>
      integer().check(qtyReceivedBase.isBiggerThanValue(0))();
}

class PurchaseItems extends Table with BaseColumns {
  TextColumn get purchaseId => text().references(Purchases, #id)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get batchId => text().references(Batches, #id)();
  // ignore: recursive_getters
  IntColumn get quantityBase =>
      integer().check(quantityBase.isBiggerThanValue(0))();
  IntColumn get lineCost => integer()();
}

/// Append-only ledger of every stock change (D-004, D-005).
/// Stock of a batch = SUM(quantityBase). Never update or delete rows;
/// correct mistakes with a compensating movement.
class StockMovements extends Table with AppendOnlyColumns {
  TextColumn get batchId => text().references(Batches, #id)();
  TextColumn get productId => text().references(Products, #id)();
  // ignore: recursive_getters
  TextColumn get type => text().check(type.isIn(movementTypes))();

  /// Signed quantity in the product's base unit.
  // ignore: recursive_getters
  IntColumn get quantityBase => integer().check(quantityBase.equals(0).not())();

  /// Signed cost value of this movement (same sign as quantityBase).
  IntColumn get costAmount => integer().withDefault(const Constant(0))();
  TextColumn get refType => text().nullable()();
  TextColumn get refId => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get createdBy => text().nullable().references(Users, #id)();
}
