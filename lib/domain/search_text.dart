// Search normalization: makes Arabic and Latin search forgiving (D-024).
import 'money.dart' show normalizeDigits;

// Letter folding so users do not have to type the exact hamza/ya/ta-marbuta.
const _fold = <int, String>{
  0x0623: 'ا', // أ
  0x0625: 'ا', // إ
  0x0622: 'ا', // آ
  0x0671: 'ا', // ٱ
  0x0649: 'ي', // ى
  0x0626: 'ي', // ئ
  0x0629: 'ه', // ة
  0x0624: 'و', // ؤ
};

/// Lower-cases, folds Arabic letter variants, drops diacritics and tatweel,
/// converts Arabic-Indic digits and collapses whitespace.
String normalizeSearch(String input) {
  final out = StringBuffer();
  for (final rune in normalizeDigits(input).runes) {
    final isDiacritic = (rune >= 0x064B && rune <= 0x065F) || rune == 0x0670;
    if (isDiacritic || rune == 0x0640) continue; // tashkeel, tatweel
    final folded = _fold[rune];
    if (folded != null) {
      out.write(folded);
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString().toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// The text stored in `products.search_key` and matched by the POS search.
String buildSearchKey({
  required String name,
  String? tradeName,
  String? activeIngredient,
}) {
  return normalizeSearch([name, tradeName, activeIngredient]
      .whereType<String>()
      .join(' '));
}
