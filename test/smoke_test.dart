import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/main.dart';

void main() {
  testWidgets('app starts', (tester) async {
    await tester.pumpWidget(const PharmacyApp());
    expect(find.text('Pharmacy System'), findsOneWidget);
  });
}
