// Diagnostic (not part of `flutter test`): writes sample receipts as PDF so a
// workflow can inspect them with poppler. Run: flutter test tool/receipt_dump_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/receipt.dart';
import 'package:pharmacy_system/services/label_pdf.dart';
import 'package:pharmacy_system/services/receipt_pdf.dart';

void main() {
  test('dump receipts', () async {
    final data = ReceiptData(
      pharmacyName: 'صيدلية الشمال',
      phone: '0912345678',
      invoiceNumber: 'INV-000001',
      issuedAt: DateTime.utc(2026, 12, 15, 10, 30),
      cashierName: 'سارة',
      lines: const [
        ReceiptLine(name: 'بنادول', unitName: 'علبة', quantity: 2, unitPrice: 800, total: 1600),
        ReceiptLine(name: 'Panadol Extra', unitName: 'شريط', quantity: 1, unitPrice: 90, total: 90),
      ],
      subtotal: 1690,
      discount: 0,
      total: 1690,
      cash: 2000,
      bank: 0,
      due: 0,
      change: 310,
    );
    final font = File('assets/fonts/NotoNaskhArabic.ttf').readAsBytesSync();
    Directory('build/receipts').createSync(recursive: true);
    for (final p in ReceiptPaper.values) {
      File('build/receipts/receipt_${p.widthMm}.pdf')
          .writeAsBytesSync(await buildReceiptPdf(data, p, fontBytes: font));
    }
    File('build/receipts/label_50x30.pdf').writeAsBytesSync(await buildLabelsPdf(
      const [LabelData(name: 'بنادول إكسترا', barcode: '4006381333931', price: 4000)],
      labelSizes[1],
      fontBytes: font,
    ));
  });
}
