import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Windows ships Segoe UI / Tahoma with Arabic glyphs, so no bundled font yet.
const List<String> _fontFallback = ['Segoe UI', 'Tahoma', 'Arial'];

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    primary: AppColors.primary,
    surface: AppColors.surface,
    error: AppColors.danger,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    fontFamilyFallback: _fontFallback,
    textTheme: ThemeData.light().textTheme.apply(
          bodyColor: AppColors.text,
          displayColor: AppColors.text,
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.primary,
      foregroundColor: AppColors.surface,
    ),
  );
}
