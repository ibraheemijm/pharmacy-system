import 'package:drift/drift.dart';

import 'auth_tables.dart';
import 'base_columns.dart';

/// Who did what. Append-only.
@DataClassName('AuditLogEntry')
class AuditLog extends Table with AppendOnlyColumns {
  TextColumn get userId => text().nullable().references(Users, #id)();
  TextColumn get action => text()();
  TextColumn get entityType => text().nullable()();
  TextColumn get entityId => text().nullable()();
  TextColumn get detailsJson => text().nullable()();
}

/// Local writes waiting to be uploaded to the cloud (D-010).
/// The sync worker reads the row's current state at upload time, so this
/// table only needs to say WHICH row changed.
@DataClassName('SyncOutboxItem')
class SyncOutbox extends Table with AppendOnlyColumns {
  TextColumn get targetTable => text()();
  TextColumn get rowId => text()();
  TextColumn get operation => text().withDefault(const Constant('upsert'))();
  DateTimeColumn get syncedAt => dateTime().nullable()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
}
