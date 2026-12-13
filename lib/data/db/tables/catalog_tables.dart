// ignore_for_file: recursive_getters
import 'package:drift/drift.dart';

import 'base_columns.dart';

class Products extends Table with BaseColumns {
  /// Display name used on the POS screen.
  TextColumn get name => text()();
  TextColumn get tradeName => text().nullable()();

  /// Scientific name; used to suggest alternatives (F2 in POS).
  TextColumn get activeIngredient => text().nullable()();
  TextColumn get category => text().nullable()();
  TextColumn get dosageForm => text().nullable()();
  TextColumn get manufacturer => text().nullable()();
  BoolColumn get requiresPrescription =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isControlled => boolean().withDefault(const Constant(false))();

  /// Reorder level, expressed in the product's base unit.
  IntColumn get minStock => integer().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  /// Normalized name + trade name + active ingredient (see `buildSearchKey`).
  /// Maintained by ProductRepository; used by the POS search (schema v5).
  TextColumn get searchKey => text().withDefault(const Constant(''))();
}

/// A product can have several barcodes (manufacturers change them).
class ProductBarcodes extends Table with BaseColumns {
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get barcode => text().unique()();
}

/// Unit ladder per product, e.g. box -> strip -> pill.
/// [factorToBase] = how many base units one of this unit contains.
class ProductUnits extends Table with BaseColumns {
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get name => text()();
  IntColumn get factorToBase =>
      integer().check(factorToBase.isBiggerThanValue(0))();
  BoolColumn get isBase => boolean().withDefault(const Constant(false))();

  /// Default selling price per one of this unit, in minor currency units (D-006).
  IntColumn get salePrice => integer().nullable()();
}
