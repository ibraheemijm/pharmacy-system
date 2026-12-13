import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Focus node of the POS search field. It lives in a provider so the global
/// shortcut layer (Esc) can refocus the field from anywhere in HomeShell.
final posSearchFocusNodeProvider = Provider<FocusNode>((ref) {
  final node = FocusNode(debugLabel: 'pos-search');
  ref.onDispose(node.dispose);
  return node;
});
