import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/services/product_csv.dart';

void main() {
  test('parses the template', () {
    final r = parseProductsCsv(csvTemplate);
    expect(r.errors, isEmpty);
    final p = r.rows.single.input;
    expect(p.name, 'بنادول');
    expect(p.tradeName, 'Panadol');
    expect(p.activeIngredient, 'باراسيتامول');
    expect(p.barcodes, ['6221000000011']);
    expect(p.minStock, 100);
    expect(p.units.map((u) => (u.name, u.factor, u.salePrice)).toList(), [
      ('حبة', 1, 50),
      ('شريط', 10, 450),
      ('علبة', 100, 4000),
    ]);
    expect(r.rows.single.line, 2);
  });

  test('semicolon delimiter, BOM, English headers, quotes, CRLF', () {
    final r = parseProductsCsv(
        '\uFEFFname;barcode;price\r\n"Adol; Extra";111|222;75\r\nSimple;;\r\n');
    expect(r.errors, isEmpty);
    expect(r.rows.length, 2);
    expect(r.rows[0].input.name, 'Adol; Extra');
    expect(r.rows[0].input.barcodes, ['111', '222']);
    expect(r.rows[0].input.units.single.salePrice, 75);
    expect(r.rows[1].input.units.single.name, 'حبة');
    expect(r.rows[1].input.units.single.salePrice, isNull);
  });

  test('Arabic digits and thousands separators', () {
    final r = parseProductsCsv('الاسم,الحد الأدنى,السعر\nأ,١٢,"١,٥٠٠"\n');
    expect(r.rows.single.input.minStock, 12);
    expect(r.rows.single.input.units.single.salePrice, 1500);
  });

  test('bad rows are reported with their line, good rows still parse', () {
    final r = parseProductsCsv('name,min_stock,units\n'
        ',5,\n' // line 2 no name
        'A,x,\n' // line 3 bad min
        'B,,علبة=100\n' // line 4 no base unit
        'C,,حبة=1;شريط=1\n' // line 5 duplicate factor
        'D,,حبة=1:abc\n' // line 6 bad price
        'E,2,حبة=1\n'); // line 7 ok
    expect(r.rows.map((x) => x.input.name), ['E']);
    expect(r.errors.map((e) => e.line), [2, 3, 4, 5, 6]);
  });

  test('missing name column and empty text', () {
    expect(parseProductsCsv('barcode\n1\n').errors.single.line, 1);
    expect(parseProductsCsv('  \n').errors, isNotEmpty);
  });

  test('quoted line breaks keep line numbers right', () {
    final r = parseProductsCsv('name,category\n"A\nB",x\nC,\n,y\n');
    expect(r.rows.map((x) => x.input.name), ['A\nB', 'C']);
    expect(r.rows[1].line, 4);
    expect(r.errors.single.line, 5);
  });
}
