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

/// What is currently typed in the POS search field, so F2 can find
/// alternatives for the top match even when it cannot be added (no stock).
class PosQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value;
}

final posQueryProvider =
    NotifierProvider<PosQueryNotifier, String>(PosQueryNotifier.new);
