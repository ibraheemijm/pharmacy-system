import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pharmacy_system/domain/receipt.dart';
import 'package:pharmacy_system/services/receipt_pdf.dart';

void main() {
  final data = ReceiptData(
    pharmacyName: 'صيدلية الشمال',
    phone: '0912345678',
    invoiceNumber: 'INV-000001',
    issuedAt: DateTime.utc(2026, 12, 15, 10, 30),
    cashierName: 'سارة',
    customerName: 'أحمد',
    lines: const [
      ReceiptLine(name: 'بنادول', unitName: 'علبة', quantity: 2, unitPrice: 800, total: 1600),
    ],
    subtotal: 1600,
    discount: 100,
    total: 1500,
    cash: 1000,
    bank: 0,
    due: 500,
    change: 0,
  );

  for (final paper in ReceiptPaper.values) {
    test('builds a PDF for ${paper.widthMm}mm paper', () async {
      final font = File('assets/fonts/NotoNaskhArabic.ttf').readAsBytesSync();
      final bytes = await buildReceiptPdf(data, paper, fontBytes: font);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(1000));
      final f = receiptFormatFromPdf(bytes, paper);
      expect(f.height.isFinite, isTrue);
      expect(f.height, greaterThan(50));
      expect(f.width, closeTo(receiptPageFormat(paper).width, 0.5));
    });
  }

  test('adapts to the paper chosen in the print dialog', () async {
    final font = File('assets/fonts/NotoNaskhArabic.ttf').readAsBytesSync();
    final roll72 = PdfPageFormat(72 * PdfPageFormat.mm, 200 * PdfPageFormat.mm);
    final b1 = await buildReceiptPdf(data, ReceiptPaper.mm80,
        fontBytes: font, target: roll72);
    expect(receiptFormatFromPdf(b1, ReceiptPaper.mm80).width,
        closeTo(roll72.width, 0.5));
    final b2 = await buildReceiptPdf(data, ReceiptPaper.mm80,
        fontBytes: font, target: PdfPageFormat.a4);
    final f = receiptFormatFromPdf(b2, ReceiptPaper.mm80);
    expect(f.width, closeTo(PdfPageFormat.a4.width, 0.5));
    expect(f.height, closeTo(PdfPageFormat.a4.height, 0.5));
  });

  test('page width follows the paper', () {
    expect(receiptPageFormat(ReceiptPaper.mm80).width,
        greaterThan(receiptPageFormat(ReceiptPaper.mm58).width));
  });
}
