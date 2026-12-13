import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repositories/product_repository.dart';
import '../shift/shift_actions.dart' show showSnack;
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
