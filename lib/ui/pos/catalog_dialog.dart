import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/product_repository.dart';
import 'product_hit_tile.dart';

/// Catalog listing used by the F1 dialog (all active products when empty).
final catalogSearchProvider =
    FutureProvider.autoDispose.family<List<ProductHit>, String>(
  (ref, q) => ref
      .watch(productRepositoryProvider)
      .search(q, allowEmpty: true, limit: 100),
);

/// F1: browse the whole catalog and pick a product. Pops the chosen hit.
class CatalogDialog extends ConsumerStatefulWidget {
  const CatalogDialog({super.key});

  @override
  ConsumerState<CatalogDialog> createState() => _CatalogDialogState();
}

class _CatalogDialogState extends ConsumerState<CatalogDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final hits = ref.watch(catalogSearchProvider(_query.trim()));
    return AlertDialog(
      title: const Text('دليل الأصناف'),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const Key('catalog_search_field'),
              autofocus: true,
              decoration: const InputDecoration(hintText: 'ابحث في الأصناف'),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: hits.when(
                loading: () => const Center(child: Text('جارٍ التحميل...')),
                error: (e, _) => Center(child: Text('خطأ: $e')),
                data: (list) => list.isEmpty
                    ? const Center(child: Text('لا توجد أصناف'))
                    : ListView(
                        children: [
                          for (final h in list)
                            ProductHitTile(
                              hit: h,
                              onTap: () => Navigator.of(context).pop(h),
                            ),
                        ],
                      ),
              ),
            ),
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
