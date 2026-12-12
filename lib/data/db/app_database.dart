import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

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
@DriftDatabase(tables: [AppSettings])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Production database file in the app documents folder.
  factory AppDatabase.open() =>
      AppDatabase(driftDatabase(name: 'pharmacy_system'));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          // if (from < 2) { ... }  // one block per version, never edited later
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
