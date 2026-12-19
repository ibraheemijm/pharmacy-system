import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/product_repository.dart';
import '../../domain/units.dart';
import '../pos/pos_providers.dart';
import 'import_dialog.dart';
import 'product_form_dialog.dart';
import 'products_providers.dart';

/// Product management: list, search, add and edit (P5-01).
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  String _query = '';

  Future<void> _openForm({String? productId}) async {
    ProductDetails? details;
    if (productId != null) {
      details = await ref.read(productRepositoryProvider).details(productId);
      if (details == null) return;
    }
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ProductFormDialog(details: details),
    );
    if (saved == true) {
      ref.invalidate(productsListProvider);
      ref.invalidate(posSearchProvider);
    }
  }

  String _subtitle(ProductHit hit) {
    final p = hit.product;
    String stock;
    if (hit.sellableStockBase <= 0) {
      stock = 'لا مخزون';
    } else {
      try {
        stock = 'المخزون: ${formatStock(hit.sellableStockBase, hit.ladder)}';
      } on ArgumentError {
        stock = 'المخزون: ${hit.sellableStockBase}';
      }
    }
    return [
      if (p.activeIngredient != null && p.activeIngredient!.isNotEmpty)
        p.activeIngredient!,
      stock,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(productsListProvider(_query.trim()));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('products_search_field'),
                  decoration:
                      const InputDecoration(hintText: 'ابحث في الأصناف'),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                key: const Key('import_products_button'),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const ImportProductsDialog(),
                ),
                child: const Text('استيراد CSV'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('add_product_button'),
                onPressed: () => _openForm(),
                child: const Text('إضافة صنف'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: list.when(
              loading: () => const Center(child: Text('جارٍ التحميل...')),
              error: (e, _) => Center(child: Text('خطأ: $e')),
              data: (hits) => hits.isEmpty
                  ? const Center(child: Text('لا توجد أصناف مطابقة'))
                  : Card(
                      child: ListView.builder(
                        itemCount: hits.length,
                        itemBuilder: (context, i) {
                          final h = hits[i];
                          return ListTile(
                            key: Key('product_row_${h.product.id}'),
                            title: Text(h.product.name),
                            subtitle: Text(_subtitle(h)),
                            trailing:
                                h.product.isActive ? null : const Text('غير فعال'),
                            onTap: () => _openForm(productId: h.product.id),
                          );
                        },
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
