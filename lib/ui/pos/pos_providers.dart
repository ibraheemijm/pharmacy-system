import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/product_repository.dart';

/// Focus node of the POS search field. It lives in a provider so the global
/// shortcut layer (Esc) can refocus the field from anywhere in HomeShell.
final posSearchFocusNodeProvider = Provider<FocusNode>((ref) {
  final node = FocusNode(debugLabel: 'pos-search');
  ref.onDispose(node.dispose);
  return node;
});

/// Search results for the POS search field. Callers pass the trimmed query.
final posSearchProvider =
    FutureProvider.autoDispose.family<List<ProductHit>, String>(
  (ref, query) => ref.watch(productRepositoryProvider).search(query),
);

/// The product the cashier last picked (result tap, or Enter on a barcode).
/// P4-03 turns picks into cart lines; until then it is only displayed.
class PosPickNotifier extends Notifier<ProductHit?> {
  @override
  ProductHit? build() => null;

  void pick(ProductHit? hit) => state = hit;
}

final posPickProvider =
    NotifierProvider<PosPickNotifier, ProductHit?>(PosPickNotifier.new);
