import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/auth_tables.dart';
import 'tables/base_columns.dart';
import 'tables/catalog_tables.dart';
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
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Production database file in the app documents folder.
  factory AppDatabase.open() =>
      AppDatabase(driftDatabase(name: 'pharmacy_system'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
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
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
