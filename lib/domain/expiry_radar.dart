// Expiry radar (30/60/90 days) and low-stock rule. Pure functions.

enum ExpiryBucket { expired, within30, within60, within90, ok }

DateTime _dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Whole days from [today] to [expiry] (negative when already expired).
int daysUntilExpiry(DateTime expiry, DateTime today) =>
    _dateOnly(expiry).difference(_dateOnly(today)).inDays;

/// A batch is expired only AFTER its expiry date (same rule as FEFO).
ExpiryBucket expiryBucket(DateTime expiry, DateTime today) {
  final days = daysUntilExpiry(expiry, today);
  if (days < 0) return ExpiryBucket.expired;
  if (days <= 30) return ExpiryBucket.within30;
  if (days <= 60) return ExpiryBucket.within60;
  if (days <= 90) return ExpiryBucket.within90;
  return ExpiryBucket.ok;
}

/// Reorder alert: a product with a reorder level (> 0) is low when stock is at
/// or below it. Products with minStock 0 never alert.
bool isLowStock({required int stockBase, required int minStockBase}) =>
    minStockBase > 0 && stockBase <= minStockBase;
