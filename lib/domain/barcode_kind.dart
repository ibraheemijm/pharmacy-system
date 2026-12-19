// Which barcode symbology to print for a product code (P5-08). Pure.

enum BarcodeKind { ean13, ean8, code128 }

bool _validEan(String digits) {
  // GS1 check digit: weights 3,1,3,1... counted from the digit before the check.
  var sum = 0;
  for (var i = 0; i < digits.length - 1; i++) {
    final d = digits.codeUnitAt(digits.length - 2 - i) - 48;
    sum += d * (i.isEven ? 3 : 1);
  }
  return (10 - sum % 10) % 10 == digits.codeUnitAt(digits.length - 1) - 48;
}

/// EAN-13 / EAN-8 only when the code has the right length and a valid check
/// digit (otherwise scanners would reject it); anything else is Code 128.
BarcodeKind barcodeKindFor(String code) {
  final isDigits = RegExp(r'^\d+$').hasMatch(code);
  if (isDigits && code.length == 13 && _validEan(code)) return BarcodeKind.ean13;
  if (isDigits && code.length == 8 && _validEan(code)) return BarcodeKind.ean8;
  return BarcodeKind.code128;
}
