import 'money.dart';

/// Parses an expiry date typed by the user into a date-only UTC value.
///
/// Accepted: `2027-12-31`, `31/12/2027`, and the common pack format
/// `12/2027` (or `12-2027`), which means the LAST day of that month.
/// Arabic-Indic digits are accepted. Returns null for anything invalid.
DateTime? parseExpiry(String input) {
  final s = normalizeDigits(input).trim().replaceAll(RegExp(r'\s+'), '');
  if (s.isEmpty) return null;

  DateTime? build(int y, int m, int d) {
    if (y < 2000 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) {
      return null;
    }
    final date = DateTime.utc(y, m, d);
    // DateTime rolls 31 Feb over to March: reject that.
    return (date.month == m && date.day == d) ? date : null;
  }

  var match = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$').firstMatch(s);
  if (match != null) {
    return build(int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
  }
  match = RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})$').firstMatch(s);
  if (match != null) {
    return build(int.parse(match[3]!), int.parse(match[2]!), int.parse(match[1]!));
  }
  match = RegExp(r'^(\d{1,2})[-/](\d{4})$').firstMatch(s);
  if (match != null) {
    final m = int.parse(match[1]!);
    final y = int.parse(match[2]!);
    if (m < 1 || m > 12) return null;
    // day 0 of the next month = last day of this month
    return build(y, m, DateTime.utc(y, m + 1, 0).day);
  }
  return null;
}
