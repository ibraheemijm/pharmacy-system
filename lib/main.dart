import 'package:flutter/widgets.dart' show TextDirection;
import 'package:material_ui/material_ui.dart';

import 'ui/theme/app_theme.dart';

void main() => runApp(const PharmacyApp());

class PharmacyApp extends StatelessWidget {
  const PharmacyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'نظام الصيدلية',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // Arabic-first UI: force RTL for the whole app (D-012).
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const Scaffold(body: Center(child: Text('نظام الصيدلية'))),
    );
  }
}
