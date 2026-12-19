import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';
import 'package:pharmacy_system/data/repositories/product_import_repository.dart';
import 'package:pharmacy_system/data/repositories/product_repository.dart';
import 'package:pharmacy_system/services/product_csv.dart';

void main() {
  late AppDatabase db;
  late ProductRepository products;
  late ProductImportRepository importer;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    products = ProductRepository(db);
    importer = ProductImportRepository(db, products);
  });
  tearDown(() => db.close());

  test('creates products with units, prices and barcodes', () async {
    final parsed = parseProductsCsv(csvTemplate);
    final rep = await importer.import(parsed.rows);
    expect(rep.created, 1);
    final hit = (await products.search('بنادول')).single;
    final d = (await products.details(hit.product.id))!;
    expect(d.units.map((u) => u.factorToBase).toList(), [100, 10, 1]);
    expect(d.units.first.salePrice, 4000);
    expect(d.barcodes, ['6221000000011']);
    expect(d.product.minStock, 100);
  });

  test('running the same file twice skips what already exists', () async {
    final parsed = parseProductsCsv(csvTemplate);
    await importer.import(parsed.rows);
    final again = await importer.import(parsed.rows);
    expect(again.created, 0);
    expect(again.skipped.single.line, 2);
    expect((await db.select(db.products).get()).length, 1);
  });

  test('a duplicate barcode skips only that row', () async {
    final parsed = parseProductsCsv('name,barcode\nA,111\nB,111\nC,333\n');
    final rep = await importer.import(parsed.rows);
    expect(rep.created, 2);
    expect(rep.skipped.single.line, 3);
    final names = (await db.select(db.products).get()).map((p) => p.name).toSet();
    expect(names, {'A', 'C'});
  });

  test('same name differing in case is a duplicate', () async {
    await importer.import(parseProductsCsv('name\nPanadol\n').rows);
    final rep = await importer.import(parseProductsCsv('name\npanadol\n').rows);
    expect(rep.created, 0);
  });
}
