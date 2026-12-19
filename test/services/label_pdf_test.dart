import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pharmacy_system/services/label_pdf.dart';

void main() {
  final font = File('assets/fonts/NotoNaskhArabic.ttf').readAsBytesSync();
  const l1 = LabelData(name: 'بنادول إكسترا', barcode: '4006381333931', price: 4000);
  const l2 = LabelData(name: 'Adol', barcode: 'ABC-1');

  int pages(List<int> pdf) =>
      RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(pdf)).length;

  test('roll: one page per label copy, sized to the label', () async {
    final b = await buildLabelsPdf([l1, l2], labelSizes[1],
        copies: 3, fontBytes: font);
    expect(String.fromCharCodes(b.take(5)), '%PDF-');
    expect(pages(b), 6);
    final m = RegExp(r'MediaBox\s*\[\s*0\s+0\s+([0-9.]+)\s+([0-9.]+)')
        .firstMatch(String.fromCharCodes(b))!;
    expect(double.parse(m.group(1)!), closeTo(50 * PdfPageFormat.mm, 0.5));
    expect(double.parse(m.group(2)!), closeTo(30 * PdfPageFormat.mm, 0.5));
  });

  test('sheet: labels are tiled on A4', () async {
    final b = await buildLabelsPdf([l1], labelSizes[0],
        copies: 30, fontBytes: font, target: PdfPageFormat.a4);
    expect(pages(b), greaterThanOrEqualTo(1));
    expect(String.fromCharCodes(b).contains('MediaBox'), isTrue);
  });

  test('bad arguments are rejected', () {
    expect(() => buildLabelsPdf([], labelSizes[0], fontBytes: font),
        throwsArgumentError);
    expect(() => buildLabelsPdf([l1], labelSizes[0], copies: 0, fontBytes: font),
        throwsArgumentError);
  });
}
