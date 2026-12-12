import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Public on purpose: Drift copies `clientDefault` expressions into generated
/// code, so it must be reachable from `app_database.dart` (which imports this).
String newUuid() => _uuid.v4();

/// Columns shared by every syncable table (D-003, D-007).
/// - UUID primary key generated on the device
/// - soft delete via [deletedAt] (never delete rows physically)
mixin BaseColumns on Table {
  TextColumn get id => text().clientDefault(newUuid)();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Immutable ledger rows (stock movements, payments, audit log): only an id
/// and a creation time. No `updatedAt`/`deletedAt` because rows never change
/// (D-005); sync pulls them by `createdAt`.
mixin AppendOnlyColumns on Table {
  TextColumn get id => text().clientDefault(newUuid)();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}
