import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

// Central keyboard layer (D-022). HomeShell wraps the whole app area in
// `Shortcuts(appShortcutMap)` + `Actions`, and each Intent is handled there,
// delegating to Riverpod providers/flows. Screens never bind keys themselves.
// Dialogs live in other routes, so these keys are inactive while one is open.

class CatalogIntent extends Intent {
  const CatalogIntent();
}

class AlternativesIntent extends Intent {
  const AlternativesIntent();
}

class ToggleUnitIntent extends Intent {
  const ToggleUnitIntent();
}

class HoldInvoiceIntent extends Intent {
  const HoldInvoiceIntent();
}

class PayIntent extends Intent {
  const PayIntent();
}

class CloseShiftIntent extends Intent {
  const CloseShiftIntent();
}

class QuickCashIntent extends Intent {
  const QuickCashIntent();
}

class FocusSearchIntent extends Intent {
  const FocusSearchIntent();
}

const Map<ShortcutActivator, Intent> appShortcutMap = {
  SingleActivator(LogicalKeyboardKey.f1): CatalogIntent(),
  SingleActivator(LogicalKeyboardKey.f2): AlternativesIntent(),
  SingleActivator(LogicalKeyboardKey.f3): ToggleUnitIntent(),
  SingleActivator(LogicalKeyboardKey.f4): HoldInvoiceIntent(),
  SingleActivator(LogicalKeyboardKey.f8): PayIntent(),
  SingleActivator(LogicalKeyboardKey.f9): CloseShiftIntent(),
  SingleActivator(LogicalKeyboardKey.f12): QuickCashIntent(),
  SingleActivator(LogicalKeyboardKey.escape): FocusSearchIntent(),
};

/// Shown at the bottom of the POS screen.
const shortcutLegend =
    'F1 دليل الأصناف · F2 البدائل · F3 الوحدة · F4 تعليق · F8 دفع · '
    'F9 إغلاق الوردية · F12 كاش سريع · Esc للبحث';
