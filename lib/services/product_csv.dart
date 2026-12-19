// Parses a products CSV (P5-07). Pure Dart: no Flutter, no database.
//
// Header row required. Column names (Arabic or English, case-insensitive):
//   name / الاسم / الصنف        (required)
//   trade_name / الاسم التجاري
//   ingredient / المادة الفعالة
//   category / الفئة · form / الشكل · manufacturer / الشركة
//   barcode / الباركود          (several: separate with |)
//   min_stock / الحد الأدنى     (base units)
//   units / الوحدات             e.g. "حبة=1:50;شريط=10:450;علبة=100:4000"
//                               (name=factor[:price]); default one unit "حبة"
//   price / السعر               price of the base unit when `units` is absent
// Delimiter (comma, semicolon or tab) is detected from the header line.

import '../data/repositories/product_repository.dart';
import '../domain/money.dart';

class ProductCsvRow {
  const ProductCsvRow(this.line, this.input);

  /// 1-based line number in the file (header is line 1).
  final int line;
  final ProductInput input;
}

class ProductCsvError {
  const ProductCsvError(this.line, this.message);

  final int line;
  final String message;

  @override
  String toString() => 'سطر $line: $message';
}

class ProductCsvResult {
  const ProductCsvResult(this.rows, this.errors);

  final List<ProductCsvRow> rows;
  final List<ProductCsvError> errors;
}

const csvTemplate =
    'الاسم,الاسم التجاري,المادة الفعالة,الباركود,الحد الأدنى,الوحدات\n'
    'بنادول,Panadol,باراسيتامول,6221000000011,100,حبة=1:50;شريط=10:450;علبة=100:4000\n';

const _aliases = <String, String>{
  'name': 'name', 'الاسم': 'name', 'الصنف': 'name', 'اسم الصنف': 'name',
  'trade_name': 'trade', 'الاسم التجاري': 'trade', 'tradename': 'trade',
  'ingredient': 'ingredient', 'المادة الفعالة': 'ingredient',
  'active_ingredient': 'ingredient',
  'category': 'category', 'الفئة': 'category',
  'form': 'form', 'الشكل': 'form', 'dosage_form': 'form',
  'manufacturer': 'manufacturer', 'الشركة': 'manufacturer',
  'barcode': 'barcode', 'الباركود': 'barcode', 'barcodes': 'barcode',
  'min_stock': 'min', 'الحد الأدنى': 'min', 'min': 'min',
  'units': 'units', 'الوحدات': 'units',
  'price': 'price', 'السعر': 'price',
};

/// Splits CSV text into records, honouring quotes (`""` is a literal quote)
/// and quoted line breaks. Returns each record with its starting line number.
List<({int line, List<String> cells})> splitCsv(String text, String delimiter) {
  final out = <({int line, List<String> cells})>[];
  var cells = <String>[];
  final cur = StringBuffer();
  var inQuotes = false;
  var line = 1, start = 1;
  var any = false; // current record has content
  void endCell() {
    cells.add(cur.toString());
    cur.clear();
  }

  void endRecord() {
    endCell();
    if (any || cells.any((c) => c.trim().isNotEmpty)) {
      out.add((line: start, cells: cells));
    }
    cells = <String>[];
    any = false;
  }

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cur.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        if (ch == '\n') line++;
        cur.write(ch);
      }
      continue;
    }
    if (ch == '"') {
      inQuotes = true;
      any = true;
    } else if (ch == delimiter) {
      endCell();
      any = true;
    } else if (ch == '\r') {
      continue;
    } else if (ch == '\n') {
      endRecord();
      line++;
      start = line;
    } else {
      cur.write(ch);
    }
  }
  endRecord();
  return out;
}

String _detectDelimiter(String headerLine) {
  var best = ',';
  var bestCount = -1;
  for (final d in [',', ';', '\t']) {
    final n = d.allMatches(headerLine).length;
    if (n > bestCount) {
      best = d;
      bestCount = n;
    }
  }
  return best;
}

ProductCsvResult parseProductsCsv(String text) {
  var t = text;
  if (t.startsWith('\uFEFF')) t = t.substring(1);
  if (t.trim().isEmpty) {
    return const ProductCsvResult([], [ProductCsvError(1, 'الملف فارغ')]);
  }
  final firstLine = t.split('\n').first;
  final records = splitCsv(t, _detectDelimiter(firstLine));
  final header = records.first.cells;
  final col = <String, int>{};
  for (var i = 0; i < header.length; i++) {
    final key = _aliases[header[i].trim().toLowerCase()];
    if (key != null) col.putIfAbsent(key, () => i);
  }
  if (!col.containsKey('name')) {
    return const ProductCsvResult(
        [], [ProductCsvError(1, 'لا يوجد عمود «الاسم» في السطر الأول')]);
  }

  String? cell(List<String> cells, String key) {
    final i = col[key];
    if (i == null || i >= cells.length) return null;
    final v = cells[i].trim();
    return v.isEmpty ? null : v;
  }

  final rows = <ProductCsvRow>[];
  final errors = <ProductCsvError>[];
  for (final rec in records.skip(1)) {
    final c = rec.cells;
    final name = cell(c, 'name');
    if (name == null) {
      errors.add(ProductCsvError(rec.line, 'الاسم فارغ'));
      continue;
    }
    int minStock = 0;
    final minText = cell(c, 'min');
    if (minText != null) {
      final m = parseAmount(minText);
      if (m == null) {
        errors.add(ProductCsvError(rec.line, 'الحد الأدنى ليس رقماً صحيحاً: $minText'));
        continue;
      }
      minStock = m;
    }

    final units = <UnitInput>[];
    String? unitError;
    final unitsText = cell(c, 'units');
    if (unitsText != null) {
      for (final part in unitsText.split(RegExp(r'[;؛]'))) {
        final p = part.trim();
        if (p.isEmpty) continue;
        final eq = p.indexOf('=');
        if (eq < 1) {
          unitError = 'وحدة غير صالحة «$p» (الصيغة اسم=عامل:سعر)';
          break;
        }
        final uname = p.substring(0, eq).trim();
        final rest = p.substring(eq + 1).split(':');
        final factor = parseAmount(rest[0]);
        int? price;
        if (rest.length > 1 && rest[1].trim().isNotEmpty) {
          price = parseAmount(rest[1]);
          if (price == null) {
            unitError = 'سعر غير صالح في «$p»';
            break;
          }
        }
        if (factor == null || factor <= 0) {
          unitError = 'عامل غير صالح في «$p»';
          break;
        }
        units.add(UnitInput(name: uname, factor: factor, salePrice: price));
      }
    } else {
      final priceText = cell(c, 'price');
      int? price;
      if (priceText != null) {
        price = parseAmount(priceText);
        if (price == null) unitError = 'السعر ليس رقماً صحيحاً: $priceText';
      }
      units.add(UnitInput(name: 'حبة', factor: 1, salePrice: price));
    }
    if (unitError != null) {
      errors.add(ProductCsvError(rec.line, unitError));
      continue;
    }
    if (units.isEmpty) {
      errors.add(ProductCsvError(rec.line, 'لا توجد وحدات'));
      continue;
    }
    if (!units.any((u) => u.factor == 1)) {
      errors.add(ProductCsvError(rec.line, 'يلزم وحدة أساسية بعامل 1'));
      continue;
    }
    if (units.map((u) => u.name).toSet().length != units.length ||
        units.map((u) => u.factor).toSet().length != units.length) {
      errors.add(ProductCsvError(rec.line, 'اسم أو عامل وحدة مكرر'));
      continue;
    }

    final barcodes = <String>[];
    final bcText = cell(c, 'barcode');
    if (bcText != null) {
      for (final b in bcText.split('|')) {
        final d = normalizeDigits(b).trim();
        if (d.isNotEmpty && !barcodes.contains(d)) barcodes.add(d);
      }
    }

    rows.add(ProductCsvRow(
      rec.line,
      ProductInput(
        name: name,
        tradeName: cell(c, 'trade'),
        activeIngredient: cell(c, 'ingredient'),
        category: cell(c, 'category'),
        dosageForm: cell(c, 'form'),
        manufacturer: cell(c, 'manufacturer'),
        minStock: minStock,
        units: units,
        barcodes: barcodes,
      ),
    ));
  }
  return ProductCsvResult(rows, errors);
}
