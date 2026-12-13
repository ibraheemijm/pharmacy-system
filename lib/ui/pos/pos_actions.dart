import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/product_repository.dart';
import '../shift/shift_actions.dart' show showSnack;
import 'alternatives_dialog.dart';
import 'cart.dart';
import 'catalog_dialog.dart';
import 'pos_providers.dart';

/// Adds [hit] to the cart and explains refusals in Arabic.
void addHitToCart(BuildContext context, WidgetRef ref, ProductHit hit) {
  switch (ref.read(cartProvider.notifier).add(hit)) {
    case CartResult.ok:
      break;
    case CartResult.outOfStock:
      showSnack(context, '«${hit.product.name}» غير متوفر في المخزون');
    case CartResult.stockLimit:
      showSnack(context, 'لا يوجد مخزون كافٍ لـ«${hit.product.name}»');
  }
}

/// F1: open the catalog, add the chosen product, return focus to search.
Future<void> openCatalogFlow(BuildContext context, WidgetRef ref) async {
  final hit = await showDialog<ProductHit>(
    context: context,
    builder: (_) => const CatalogDialog(),
  );
  if (hit != null && context.mounted) addHitToCart(context, ref, hit);
  final node = ref.read(posSearchFocusNodeProvider);
  if (node.context != null) node.requestFocus();
}

/// F3 / Tab: next unit for the selected cart line.
void toggleSelectedUnit(BuildContext context, WidgetRef ref) {
  if (ref.read(cartProvider.notifier).cycleUnit() == CartResult.stockLimit) {
    showSnack(context, 'الكمية محدودة بالمخزون المتاح');
  }
}

/// F2: alternatives with the same active ingredient. The source is the top
/// match of what is typed in the search field, otherwise the selected cart
/// line.
Future<void> openAlternativesFlow(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(productRepositoryProvider);
  final query = ref.read(posQueryProvider).trim();
  ProductHit? source;
  if (query.isNotEmpty) {
    final found = await repo.search(query, limit: 1);
    if (found.isNotEmpty) source = found.first;
  } else {
    final cart = ref.read(cartProvider);
    if (cart.selected >= 0 && cart.selected < cart.lines.length) {
      source = cart.lines[cart.selected].hit;
    }
  }
  if (!context.mounted) return;
  if (source == null) {
    showSnack(context, 'اختر صنفاً (ابحث عنه أو حدّده في السلة) لعرض بدائله');
    return;
  }
  final alts = await repo.alternatives(source.product.id);
  if (!context.mounted) return;
  if (alts.isEmpty) {
    showSnack(context, 'لا توجد بدائل لـ«${source.product.name}»');
    return;
  }
  final hit = await showDialog<ProductHit>(
    context: context,
    builder: (_) =>
        AlternativesDialog(sourceName: source!.product.name, hits: alts),
  );
  if (hit != null && context.mounted) addHitToCart(context, ref, hit);
  final node = ref.read(posSearchFocusNodeProvider);
  if (node.context != null) node.requestFocus();
}
