import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/barcode_kind.dart';

void main() {
  test('valid EAN-13 and EAN-8', () {
    expect(barcodeKindFor('4006381333931'), BarcodeKind.ean13);
    expect(barcodeKindFor('96385074'), BarcodeKind.ean8);
  });

  test('wrong check digit or length falls back to Code 128', () {
    expect(barcodeKindFor('4006381333932'), BarcodeKind.code128);
    expect(barcodeKindFor('96385075'), BarcodeKind.code128);
    expect(barcodeKindFor('12345'), BarcodeKind.code128);
    expect(barcodeKindFor('AB-123'), BarcodeKind.code128);
  });
}
