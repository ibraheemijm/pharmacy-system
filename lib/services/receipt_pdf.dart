import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/money.dart';
import '../domain/receipt.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String formatReceiptDate(DateTime utc) {
  final d = utc.toLocal();
  return '${d.year}-${_two(d.month)}-${_two(d.day)}  ${_two(d.hour)}:${_two(d.minute)}';
}

/// Roll-paper page format for a receipt.
PdfPageFormat receiptPageFormat(ReceiptPaper paper) => PdfPageFormat(
      paper.widthMm * PdfPageFormat.mm,
      double.infinity,
      marginAll: 3 * PdfPageFormat.mm,
    );

/// Builds the receipt as a PDF sized for a thermal roll (RTL, Arabic font).
/// Printing it through the installed Windows printer driver works with any
/// printer, thermal or not.
Future<Uint8List> buildReceiptPdf(
  ReceiptData r,
  ReceiptPaper paper, {
  Uint8List? fontBytes,
  PdfPageFormat? target,
}) async {
  final bytes = fontBytes ??
      (await rootBundle.load('assets/fonts/NotoNaskhArabic.ttf'))
          .buffer
          .asUint8List();
  final font = pw.Font.ttf(ByteData.sublistView(bytes));
  // `target` is the paper chosen in the print dialog (D-034). A roll narrower
  // than 100 mm is used as is; a sheet (A4...) gets the receipt at its real
  // width in the top centre, so it is never stretched to the sheet.
  final isSheet = target != null && target.width > 100 * PdfPageFormat.mm;
  final pageWidth = (target != null && !isSheet) ? target.width : paper.widthMm * PdfPageFormat.mm;
  final small = pageWidth < 70 * PdfPageFormat.mm;
  final base = pw.TextStyle(font: font, fontSize: small ? 8 : 9.5);
  final bold = base.copyWith(fontWeight: pw.FontWeight.bold);
  final big = base.copyWith(fontSize: small ? 11 : 13, fontWeight: pw.FontWeight.bold);

  pw.Widget center(String t, [pw.TextStyle? s]) => pw.Center(
        child: pw.Text(t, style: s ?? base, textAlign: pw.TextAlign.center),
      );
  pw.Widget row(String label, String value, [pw.TextStyle? s]) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: s ?? base),
            pw.Text(value, style: s ?? base),
          ],
        ),
      );
  final rule = pw.Divider(thickness: 0.5, height: 6);

  final doc = pw.Document();
  final margin = 3 * PdfPageFormat.mm;
  final rollFormat = PdfPageFormat(pageWidth, double.infinity, marginAll: margin);
  pw.Widget wrap(pw.Widget body) => isSheet
      ? pw.Align(
          alignment: pw.Alignment.topCenter,
          child: pw.SizedBox(
              width: paper.widthMm * PdfPageFormat.mm - 2 * margin, child: body),
        )
      : body;
  doc.addPage(pw.Page(
    pageFormat: isSheet
        ? PdfPageFormat(target.width, target.height, marginAll: 10 * PdfPageFormat.mm)
        : rollFormat,
    textDirection: pw.TextDirection.rtl,
    build: (_) => wrap(pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        center(r.pharmacyName, big),
        if (r.phone != null && r.phone!.isNotEmpty) center(r.phone!),
        rule,
        row('فاتورة', r.invoiceNumber, bold),
        row('التاريخ', formatReceiptDate(r.issuedAt)),
        if (r.cashierName != null) row('الكاشير', r.cashierName!),
        if (r.customerName != null) row('العميل', r.customerName!),
        rule,
        for (final l in r.lines) ...[
          pw.Text(l.name, style: bold),
          row(
            '${l.quantity} ${l.unitName} × ${formatAmount(l.unitPrice)}',
            formatAmount(l.total),
          ),
        ],
        rule,
        if (r.discount > 0) ...[
          row('المجموع', formatAmount(r.subtotal)),
          row('الخصم', formatAmount(r.discount)),
        ],
        row('الإجمالي', formatAmount(r.total), big),
        if (r.cash > 0) row('نقد', formatAmount(r.cash)),
        if (r.bank > 0) row('بنك', formatAmount(r.bank)),
        if (r.change != null && r.change! > 0)
          row('الباقي للزبون', formatAmount(r.change!)),
        if (r.due > 0) row('آجل', formatAmount(r.due), bold),
        rule,
        center(r.footer == null || r.footer!.isEmpty
            ? 'شكراً لزيارتكم'
            : r.footer!),
      ],
    )),
  ));
  return doc.save();
}

/// Reads the real page size (points) from a generated receipt PDF.
///
/// The receipt page is built with an unbounded height so it fits its content;
/// the PDF then carries a finite MediaBox. Printer drivers cannot handle an
/// infinite height (D-033: this produced blank prints), so the printing layer
/// must be given this finite format instead.
PdfPageFormat receiptFormatFromPdf(Uint8List bytes, ReceiptPaper paper) {
  final text = String.fromCharCodes(bytes);
  final m = RegExp(
    r'MediaBox\s*\[\s*0\s+0\s+([0-9.]+)\s+([0-9.]+)\s*\]',
  ).firstMatch(text);
  final fallback = receiptPageFormat(paper);
  if (m == null) {
    return PdfPageFormat(fallback.width, 600 * PdfPageFormat.mm / 2);
  }
  final w = double.parse(m.group(1)!);
  final h = double.parse(m.group(2)!);
  return PdfPageFormat(w, h);
}
