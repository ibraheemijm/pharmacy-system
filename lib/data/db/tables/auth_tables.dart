import 'package:drift/drift.dart';

import 'base_columns.dart';

/// Role such as owner / pharmacist / cashier.
class Roles extends Table with BaseColumns {
  TextColumn get name => text().unique()();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();
}

/// Catalog of permission codes (e.g. `sale.discount`, `shift.close`).
class Permissions extends Table {
  TextColumn get code => text()();
  TextColumn get description => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {code};
}

class RolePermissions extends Table {
  TextColumn get roleId => text().references(Roles, #id)();
  TextColumn get permissionCode => text().references(Permissions, #code)();

  @override
  Set<Column> get primaryKey => {roleId, permissionCode};
}

class Users extends Table with BaseColumns {
  TextColumn get username => text().unique()();
  TextColumn get displayName => text()();

  /// PIN is stored only as salted hash (hashing implemented in P3-01).
  TextColumn get pinHash => text()();
  TextColumn get pinSalt => text()();
  TextColumn get roleId => text().references(Roles, #id)();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}
