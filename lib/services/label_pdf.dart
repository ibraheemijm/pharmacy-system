import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/barcode_kind.dart';
import '../domain/money.dart';

class LabelSize {
  const LabelSize(this.name, this.widthMm, this.heightMm);

  final String name;
  final double widthMm;
  final double heightMm;
}

const labelSizes = <LabelSize>[
  LabelSize('40×25 مم', 40, 25),
  LabelSize('50×30 مم', 50, 30),
  LabelSize('60×40 مم', 60, 40),
];

class LabelData {
  const LabelData({required this.name, required this.barcode, this.price});

  final String name;
  final String barcode;

  /// Whole pounds; null = no price on the label.
  final int? price;
}

pw.Barcode _barcode(String code) => switch (barcodeKindFor(code)) {
      BarcodeKind.ean13 => pw.Barcode.ean13(),
      BarcodeKind.ean8 => pw.Barcode.ean8(),
      BarcodeKind.code128 => pw.Barcode.code128(),
    };

/// One label per page (label printers), or — when [target] is a big sheet
/// (A4...) — labels tiled on the sheet. [copies] repeats every label.
Future<Uint8List> buildLabelsPdf(
  List<LabelData> labels,
  LabelSize size, {
  int copies = 1,
  Uint8List? fontBytes,
  PdfPageFormat? target,
}) async {
  if (labels.isEmpty) throw ArgumentError('no labels');
  if (copies < 1 || copies > 500) {
    throw ArgumentError.value(copies, 'copies', 'must be 1..500');
  }
  final bytes = fontBytes ??
      (await rootBundle.load('assets/fonts/NotoNaskhArabic.ttf'))
          .buffer
          .asUint8List();
  final font = pw.Font.ttf(ByteData.sublistView(bytes));
  final w = size.widthMm * PdfPageFormat.mm;
  final h = size.heightMm * PdfPageFormat.mm;
  final pad = 1.5 * PdfPageFormat.mm;
  final nameStyle = pw.TextStyle(font: font, fontSize: size.heightMm < 28 ? 7 : 8.5);
  final priceStyle = pw.TextStyle(
    font: font,
    fontSize: size.heightMm < 28 ? 8 : 10,
    fontWeight: pw.FontWeight.bold,
  );

  pw.Widget one(LabelData l) => pw.Container(
        width: w,
        height: h,
        padding: pw.EdgeInsets.all(pad),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(l.name,
                style: nameStyle,
                maxLines: 2,
                textDirection: pw.TextDirection.rtl,
                textAlign: pw.TextAlign.center),
            pw.Expanded(
              child: pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 1),
                child: pw.BarcodeWidget(
                  barcode: _barcode(l.barcode),
                  data: l.barcode,
                  drawText: true,
                  textStyle: pw.TextStyle(font: font, fontSize: 6),
                ),
              ),
            ),
            if (l.price != null)
              pw.Text('${formatAmount(l.price!)} ج',
                  style: priceStyle,
                  textDirection: pw.TextDirection.rtl,
                  textAlign: pw.TextAlign.center),
          ],
        ),
      );

  final all = [
    for (final l in labels)
      for (var i = 0; i < copies; i++) l,
  ];
  final doc = pw.Document();
  final isSheet = target != null && target.width > 100 * PdfPageFormat.mm;
  if (isSheet) {
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat(target.width, target.height,
          marginAll: 8 * PdfPageFormat.mm),
      build: (_) => [
        pw.Wrap(
          spacing: 2 * PdfPageFormat.mm,
          runSpacing: 2 * PdfPageFormat.mm,
          children: [
            for (final l in all)
              pw.Container(
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(width: 0.3, color: PdfColors.grey500),
                ),
                child: one(l),
              ),
          ],
        ),
      ],
    ));
  } else {
    final fmt = PdfPageFormat(w, h);
    for (final l in all) {
      doc.addPage(pw.Page(pageFormat: fmt, build: (_) => one(l)));
    }
  }
  return doc.save();
}
