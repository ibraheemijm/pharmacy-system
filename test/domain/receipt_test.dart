import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/receipt.dart';

void main() {
  test('lines of the same product/unit/price are merged', () {
    final merged = mergeReceiptLines(const [
      ReceiptLine(name: 'Panadol', unitName: 'حبة', quantity: 150, unitPrice: 8, total: 1200),
      ReceiptLine(name: 'Panadol', unitName: 'حبة', quantity: 50, unitPrice: 8, total: 400),
      ReceiptLine(name: 'Panadol', unitName: 'علبة', quantity: 1, unitPrice: 800, total: 800),
    ]);
    expect(merged, hasLength(2));
    expect([merged[0].quantity, merged[0].total], [200, 1600]);
    expect(merged[1].unitName, 'علبة');
  });

  test('paper setting parsing defaults to 80mm', () {
    expect(ReceiptPaper.fromSetting('58'), ReceiptPaper.mm58);
    expect(ReceiptPaper.fromSetting('80'), ReceiptPaper.mm80);
    expect(ReceiptPaper.fromSetting(null), ReceiptPaper.mm80);
    expect(ReceiptPaper.mm58.widthMm, 58);
  });
}
