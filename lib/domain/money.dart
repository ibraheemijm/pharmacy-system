// Money input/output helpers (D-021: whole Sudanese pounds, no fractions).

const _arabicIndic = '٠١٢٣٤٥٦٧٨٩';
const _persian = '۰۱۲۳۴۵۶۷۸۹';

/// Converts Arabic-Indic (٠-٩) and Persian (۰-۹) digits to ASCII digits.
String normalizeDigits(String input) {
  final out = StringBuffer();
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    var i = _arabicIndic.indexOf(ch);
    if (i < 0) i = _persian.indexOf(ch);
    out.write(i >= 0 ? i.toString() : ch);
  }
  return out.toString();
}

/// Parses user input into whole pounds. Returns null for empty text,
/// letters, decimals, negatives or absurdly long numbers.
/// Thousands separators (`,` `٬` `،`) and spaces are ignored.
int? parseAmount(String input) {
  final cleaned =
      normalizeDigits(input).replaceAll(RegExp(r'[,٬،\s]'), '');
  if (cleaned.isEmpty || cleaned.length > 12) return null;
  if (!RegExp(r'^\d+$').hasMatch(cleaned)) return null;
  return int.parse(cleaned);
}

/// `1234567` -> `1,234,567` (ASCII digits, minus sign for negatives).
String formatAmount(int amount) {
  final digits = amount.abs().toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return amount < 0 ? '-$out' : out.toString();
}
