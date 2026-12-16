import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/shortage_repository.dart';

/// Low-stock alerts and a suggested purchase list (P5-06). Quantities are in
/// the product's base (smallest) unit.
class ShortagesScreen extends ConsumerStatefulWidget {
  const ShortagesScreen({super.key});

  @override
  ConsumerState<ShortagesScreen> createState() => _ShortagesScreenState();
}

class _ShortagesScreenState extends ConsumerState<ShortagesScreen> {
  List<ShortageItem>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await ref.read(shortageRepositoryProvider).shortages();
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) {
      return const Center(
        child: Text('لا نواقص: كل الأصناف فوق حدّها الأدنى', key: Key('short_empty')),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('النواقص واقتراح الشراء', style: TextStyle(fontSize: 20)),
              const Spacer(),
              Text('${items.length} صنف', key: const Key('short_count')),
              IconButton(
                key: const Key('short_refresh'),
                onPressed: _load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const Divider(),
          Expanded(
            child: ListView(
              children: [
                for (final i in items)
                  ListTile(
                    key: Key('short_${i.productId}'),
                    title: Text(i.name),
                    subtitle: Text(
                      'المتوفر ${i.stock} · الحد الأدنى ${i.minStock} · '
                      'مبيع آخر 30 يوماً ${i.sold30 < 0 ? 0 : i.sold30}',
                    ),
                    trailing: Text('اطلب ${i.suggested}'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
