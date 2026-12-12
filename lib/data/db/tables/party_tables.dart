import 'package:drift/drift.dart';

import 'base_columns.dart';

class Suppliers extends Table with BaseColumns {
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get notes => text().nullable()();
}

class Customers extends Table with BaseColumns {
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();

  /// Maximum credit (آجل) allowed, minor currency units; 0 = no credit.
  IntColumn get creditLimit => integer().withDefault(const Constant(0))();
  TextColumn get notes => text().nullable()();
}
