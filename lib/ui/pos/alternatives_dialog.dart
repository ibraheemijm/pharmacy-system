import 'package:material_ui/material_ui.dart';

import '../../data/repositories/product_repository.dart';
import 'product_hit_tile.dart';

/// F2: products with the same active ingredient. Pops the chosen hit.
class AlternativesDialog extends StatelessWidget {
  const AlternativesDialog({
    super.key,
    required this.sourceName,
    required this.hits,
  });

  final String sourceName;
  final List<ProductHit> hits;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('بدائل «$sourceName»'),
      content: SizedBox(
        width: 520,
        height: 380,
        child: ListView(
          children: [
            for (final h in hits)
              ProductHitTile(hit: h, onTap: () => Navigator.of(context).pop(h)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}
