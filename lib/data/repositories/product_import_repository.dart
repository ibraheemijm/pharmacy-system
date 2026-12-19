import 'package:drift/drift.dart';

import '../../services/product_csv.dart';
import '../db/app_database.dart';
import 'product_repository.dart';

class ImportReport {
  const ImportReport({
    required this.created,
    required this.skipped,
    required this.failed,
  });

  final int created;

  /// Rows not imported because the product (name or barcode) already exists.
  final List<ProductCsvError> skipped;
  final List<ProductCsvError> failed;
}

/// Bulk-creates products from parsed CSV rows (P5-07). Existing products are
/// never touched: a row whose name or barcode already exists is skipped.
class ProductImportRepository {
  ProductImportRepository(this._db, this._products);

  final AppDatabase _db;
  final ProductRepository _products;

  Future<ImportReport> import(List<ProductCsvRow> rows, {String? userId}) async {
    var created = 0;
    final skipped = <ProductCsvError>[];
    final failed = <ProductCsvError>[];
    for (final r in rows) {
      final name = r.input.name.trim();
      final dup = await (_db.select(_db.products)
            ..where((p) =>
                p.name.lower().equals(name.toLowerCase()) & p.deletedAt.isNull())
            ..limit(1))
          .getSingleOrNull();
      if (dup != null) {
        skipped.add(ProductCsvError(r.line, 'الصنف موجود: $name'));
        continue;
      }
      try {
        await _products.create(r.input, userId: userId);
        created++;
      } on DuplicateBarcodeException catch (e) {
        skipped.add(ProductCsvError(r.line, 'الباركود موجود: ${e.barcode}'));
      } on ArgumentError catch (e) {
        failed.add(ProductCsvError(r.line, '${e.message}'));
      }
    }
    return ImportReport(created: created, skipped: skipped, failed: failed);
  }
}
