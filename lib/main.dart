import 'package:material_ui/material_ui.dart';

void main() => runApp(const PharmacyApp());

class PharmacyApp extends StatelessWidget {
  const PharmacyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'Pharmacy System',
      home: Scaffold(body: Center(child: Text('Pharmacy System'))),
    );
  }
}
