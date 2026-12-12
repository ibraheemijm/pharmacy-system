import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/auth_tables.dart';
import 'tables/base_columns.dart';
import 'tables/catalog_tables.dart';
import 'tables/inventory_tables.dart';
import 'tables/party_tables.dart';

part 'app_database.g.dart';

/// Key/value app settings (pharmacy name, printer, backup state...).
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {key};
}

/// Local source of truth (docs/DECISIONS.md D-001).
///
/// Schema changes: bump [schemaVersion] and add a step in `onUpgrade`.
/// NEVER edit an old step (see CLAUDE.md rules).
@DriftDatabase(
  tables: [
    AppSettings,
    Roles,
    Permissions,
    RolePermissions,
    Users,
    Products,
    ProductBarcodes,
    ProductUnits,
    Suppliers,
    Customers,
    Purchases,
    Batches,
    PurchaseItems,
    StockMovements,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Production database file in the app documents folder.
  factory AppDatabase.open() =>
      AppDatabase(driftDatabase(name: 'pharmacy_system'));

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createViews();
        },
        onUpgrade: (m, from, to) async {
          // One block per version. NEVER edit an existing block.
          if (from < 2) {
            // P1-01..P1-04 (referenced tables first because of foreign keys).
            for (final t in <TableInfo>[
              roles,
              permissions,
              rolePermissions,
              users,
              products,
              productBarcodes,
              productUnits,
              suppliers,
              customers,
            ]) {
              await m.createTable(t);
            }
          }
          if (from < 3) {
            // P1-05, P1-06: purchases, batches, stock ledger + stock view.
            for (final t in <TableInfo>[
              purchases,
              batches,
              purchaseItems,
              stockMovements,
            ]) {
              await m.createTable(t);
            }
            await _createViews();
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Read-only views. `IF NOT EXISTS` keeps this safe to call from any step.
  /// Stock is always computed from movements, never stored (D-004).
  Future<void> _createViews() async {
    await customStatement('''
CREATE VIEW IF NOT EXISTS v_batch_stock AS
SELECT batch_id, product_id,
       SUM(quantity_base) AS qty,
       SUM(cost_amount)   AS cost
FROM stock_movements
GROUP BY batch_id, product_id
''');
  }

  /// Current stock of one batch in base units.
  Future<int> batchStock(String batchId) async {
    final row = await customSelect(
      'SELECT COALESCE(SUM(qty), 0) AS q FROM v_batch_stock WHERE batch_id = ?',
      variables: [Variable.withString(batchId)],
      readsFrom: {stockMovements},
    ).getSingle();
    return row.read<int>('q');
  }

  /// Current stock of one product (all batches) in base units.
  Future<int> productStock(String productId) async {
    final row = await customSelect(
      'SELECT COALESCE(SUM(qty), 0) AS q FROM v_batch_stock WHERE product_id = ?',
      variables: [Variable.withString(productId)],
      readsFrom: {stockMovements},
    ).getSingle();
    return row.read<int>('q');
  }
}
