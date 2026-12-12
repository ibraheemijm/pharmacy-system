import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/ui/theme/app_colors.dart';
import 'package:pharmacy_system/ui/theme/app_theme.dart';

void main() {
  test('theme uses brand colors', () {
    final theme = buildAppTheme();
    expect(theme.colorScheme.primary, AppColors.primary);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
  });

  test('brand text color is dark slate', () {
    expect(AppColors.text, const Color(0xFF1E293B));
  });
}
