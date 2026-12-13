import 'package:material_ui/material_ui.dart';

import '../../data/repositories/product_repository.dart';
import '../../domain/units.dart';

String _monthYear(DateTime d) =>
    '${d.month.toString().padLeft(2, '0')}/${d.year}';

/// One search result row: name, ingredient, stock, nearest expiry, flags.
class ProductHitTile extends StatelessWidget {
  const ProductHitTile({super.key, required this.hit, required this.onTap});

  final ProductHit hit;
  final VoidCallback onTap;

  String _stockText() {
    try {
      return formatStock(hit.sellableStockBase, hit.ladder);
    } on ArgumentError {
      return hit.sellableStockBase.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = hit.product;
    final inStock = hit.sellableStockBase > 0;
    final parts = <String>[
      if (p.activeIngredient != null && p.activeIngredient!.isNotEmpty)
        p.activeIngredient!,
      if (inStock) 'المخزون: ${_stockText()}',
      if (hit.nearestExpiry != null) 'ينتهي ${_monthYear(hit.nearestExpiry!)}',
      if (p.requiresPrescription) 'بوصفة',
      if (p.isControlled) 'مراقب',
    ];
    return ListTile(
      key: Key('hit_${p.id}'),
      dense: true,
      title: Text(p.name),
      subtitle: parts.isEmpty ? null : Text(parts.join(' · ')),
      trailing: inStock
          ? null
          : Text(
              'غير متوفر',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
      onTap: onTap,
    );
  }
}
