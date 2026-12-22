import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/search_text.dart';
import '../../services/db_key_store.dart';
import '../sync/sync_schema.dart';
import 'encryption.dart';
import 'tables/auth_tables.dart';
import 'tables/base_columns.dart';
import 'tables/catalog_tables.dart';
import 'tables/finance_tables.dart';
import 'tables/inventory_tables.dart';
import 'tables/party_tables.dart';
import 'tables/sales_tables.dart';
import 'tables/system_tables.dart';

part 'app_database.g.dart';

/// Key/value app settings (pharmacy name, printer, backup state...).
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {key};
}

/// The live database file: `<Documents>/pharmacy_system.sqlite` (the location
/// drift_flutter used before P6-02).
Future<File> databaseFile() async {
  final dir = await getApplicationDocumentsDirectory();
  return File(p.join(dir.path, 'pharmacy_system.sqlite'));
}

/// Local source of truth (docs/DECISIONS.md D-001).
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
    StockCounts,
    StockCountItems,
    Shifts,
    Invoices,
    InvoiceItems,
    Payments,
    SalesReturns,
    SalesReturnItems,
    Expenses,
    CustomerLedger,
    SupplierLedger,
    SupplierReturns,
    SupplierReturnItems,
    AuditLog,
    SyncOutbox,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Production database file in the app documents folder.
  ///
  /// Encrypted with a key kept in the OS secure storage (D-041). A database
  /// created before P6-02 is encrypted in place on first start.
  factory AppDatabase.open() => AppDatabase(LazyDatabase(() async {
        final file = await databaseFile();
        final keys = DbKeyStore();
        final String key;
        if (file.existsSync() && !isPlainSqlite(file)) {
          // Encrypted already: a missing key must never be replaced silently.
          key = await keys.read() ?? (throw DbKeyMissingException());
        } else {
          key = await keys.readOrCreate();
          prepareEncryptedFile(file, key);
        }
        return NativeDatabase.createInBackground(
          file,
          setup: (raw) => applyDbKey(raw, key),
        );
      }));

  @override
  int get schemaVersion => currentSchemaVersion;

  /// Newest schema this build understands (restore rejects anything newer).
  static const currentSchemaVersion = 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createViews();
          await _createOutboxTriggers();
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
          if (from < 4) {
            // P1-07..P1-10: sales, returns, finance ledgers, audit, outbox.
            for (final t in <TableInfo>[
              shifts,
              invoices,
              invoiceItems,
              payments,
              salesReturns,
              salesReturnItems,
              expenses,
              customerLedger,
              supplierLedger,
              supplierReturns,
              supplierReturnItems,
              auditLog,
              syncOutbox,
            ]) {
              await m.createTable(t);
            }
            await _createViews();
          }
          if (from < 5) {
            // P4-02: normalized, Arabic-aware search column on products.
            final cols = await customSelect("PRAGMA table_info('products')").get();
            final hasKey = cols.any((c) => c.read<String>('name') == 'search_key');
            if (!hasKey) await m.addColumn(products, products.searchKey);
            for (final p in await select(products).get()) {
              await (update(products)..where((t) => t.id.equals(p.id))).write(
                ProductsCompanion(
                  searchKey: Value(buildSearchKey(
                    name: p.name,
                    tradeName: p.tradeName,
                    activeIngredient: p.activeIngredient,
                  )),
                ),
              );
            }
          }
          if (from < 6) {
            // P4-05: held invoices keep their cart as JSON on the invoice.
            final cols = await customSelect("PRAGMA table_info('invoices')").get();
            if (cols.isEmpty) {
              // Only hand-built test databases lack the table; real ones
              // created it in step 3 (and with the current definition).
              await m.createTable(invoices);
            } else if (!cols.any((c) => c.read<String>('name') == 'held_payload')) {
              await m.addColumn(invoices, invoices.heldPayload);
            }
          }
          if (from < 7) {
            // P5-04: stock count worksheets (createTable is IF NOT EXISTS).
            await m.createTable(stockCounts);
            await m.createTable(stockCountItems);
          }
          if (from < 8) {
            // P7-02: every write to a synced table is queued in sync_outbox.
            await m.createTable(syncOutbox); // IF NOT EXISTS; hand-built old DBs lack it
            await _createOutboxTriggers();
            await _backfillOutbox();
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  static const _appendOnlyTables = <String>[
    'stock_movements',
    'payments',
    'sales_returns',
    'sales_return_items',
    'customer_ledger',
    'supplier_ledger',
    'supplier_returns',
    'supplier_return_items',
    'audit_log',
  ];

  /// Current debt of a customer (positive = customer owes us).
  Future<int> customerBalance(String customerId) async {
    final row = await customSelect(
      'SELECT COALESCE(SUM(amount), 0) AS b FROM customer_ledger WHERE customer_id = ?',
      variables: [Variable.withString(customerId)],
      readsFrom: {customerLedger},
    ).getSingle();
    return row.read<int>('b');
  }

  /// Current debt to a supplier (positive = we owe the supplier).
  Future<int> supplierBalance(String supplierId) async {
    final row = await customSelect(
      'SELECT COALESCE(SUM(amount), 0) AS b FROM supplier_ledger WHERE supplier_id = ?',
      variables: [Variable.withString(supplierId)],
      readsFrom: {supplierLedger},
    ).getSingle();
    return row.read<int>('b');
  }

  /// Read-only views and append-only triggers. `IF NOT EXISTS` keeps this safe to call from any step.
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
    await customStatement('''
CREATE VIEW IF NOT EXISTS v_customer_balance AS
SELECT customer_id, SUM(amount) AS balance
FROM customer_ledger GROUP BY customer_id
''');
    await customStatement('''
CREATE VIEW IF NOT EXISTS v_supplier_balance AS
SELECT supplier_id, SUM(amount) AS balance
FROM supplier_ledger GROUP BY supplier_id
''');
    // Append-only guarantee (D-005): ledgers can never be changed or deleted.
    for (final t in _appendOnlyTables) {
      for (final op in ['UPDATE', 'DELETE']) {
        await customStatement('''
CREATE TRIGGER IF NOT EXISTS trg_${t}_no_${op.toLowerCase()}
BEFORE $op ON $t
BEGIN SELECT RAISE(ABORT, 'append-only table: $t'); END
''');
      }
    }
  }

  /// Outbox capture (D-010/D-046): INSERT/UPDATE on every synced table queues
  /// `(table,row)`. Writes made while applying cloud data (`sync_applying`=1)
  /// are not queued, so a pull never echoes back.
  Future<Set<String>> _existingSyncTables() async {
    final rows = await customSelect("SELECT name FROM sqlite_master WHERE type = 'table'").get();
    final have = rows.map((r) => r.read<String>('name')).toSet();
    return syncTableNames.where(have.contains).toSet();
  }

  Future<void> _createOutboxTriggers() async {
    for (final t in await _existingSyncTables()) {
      for (final op in ['INSERT', 'UPDATE']) {
        await customStatement('''
CREATE TRIGGER IF NOT EXISTS trg_${t}_outbox_${op.toLowerCase()}
AFTER $op ON $t
WHEN COALESCE((SELECT value FROM app_settings WHERE key = 'sync_applying'), '0') <> '1'
BEGIN
  INSERT INTO sync_outbox (id, created_at, target_table, row_id, operation, attempts)
  VALUES (lower(hex(randomblob(16))), CAST(strftime('%s','now') AS INTEGER), '$t', NEW.id, 'upsert', 0);
END
''');
      }
    }
  }

  /// Queues every row again (used when sync is switched on after a period
  /// with it off, during which the outbox is discarded).
  Future<void> requeueAllForSync() => _backfillOutbox();

  /// First sync after upgrading: queue every existing row once.
  Future<void> _backfillOutbox() async {
    for (final t in await _existingSyncTables()) {
      await customStatement('''
INSERT INTO sync_outbox (id, created_at, target_table, row_id, operation, attempts)
SELECT lower(hex(randomblob(16))), CAST(strftime('%s','now') AS INTEGER), '$t', id, 'upsert', 0 FROM $t
''');
    }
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
