// Purchase suggestion for products running low. Pure; base units.

/// How many base units to order so that stock covers about [coverDays] of
/// recent sales and never less than twice the reorder level.
///
/// [sold] is the net quantity sold over the last [windowDays] days.
/// Returns 0 when the product is not low (stock above its reorder level).
int suggestedOrder({
  required int minStock,
  required int stock,
  required int sold,
  int windowDays = 30,
  int coverDays = 30,
}) {
  if (minStock <= 0 || stock > minStock) return 0;
  final perDay = sold <= 0 ? 0.0 : sold / windowDays;
  final byDemand = (perDay * coverDays).ceil();
  final target = byDemand > minStock * 2 ? byDemand : minStock * 2;
  final need = target - stock;
  return need > 0 ? need : 0;
}
