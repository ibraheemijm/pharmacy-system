import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacy_system/main.dart';
import 'package:pharmacy_system/ui/theme/app_colors.dart';
import 'package:pharmacy_system/ui/theme/app_theme.dart';

void main() {
  testWidgets('app starts in RTL with Arabic title', (tester) async {
    await tester.pumpWidget(const PharmacyApp());
    final finder = find.text('نظام الصيدلية');
    expect(finder, findsOneWidget);
    expect(Directionality.of(tester.element(finder)), TextDirection.rtl);
  });

  test('theme uses brand colors', () {
    final theme = buildAppTheme();
    expect(theme.colorScheme.primary, AppColors.primary);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
  });
}
