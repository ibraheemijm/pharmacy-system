import 'package:flutter/widgets.dart' show TextDirection, Directionality;
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/main.dart';
import 'package:pharmacy_system/ui/theme/app_colors.dart';
import 'package:pharmacy_system/ui/theme/app_theme.dart';

void main() {
  testWidgets('app starts in RTL with Arabic title', (tester) async {
    await tester.pumpWidget(const PharmacyApp());
    expect(find.text('نظام الصيدلية'), findsOneWidget);
    final dir = tester.widget<Directionality>(find.byType(Directionality).first);
    expect(dir.textDirection, TextDirection.rtl);
  });

  test('theme uses brand colors', () {
    final theme = buildAppTheme();
    expect(theme.colorScheme.primary, AppColors.primary);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
  });
}
