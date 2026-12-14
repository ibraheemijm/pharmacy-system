import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/product_repository.dart';
import '../../domain/money.dart';
import '../home/home_tab.dart';
import '../shift/shift_actions.dart' show showSnack;
import '../shift/shift_dialogs.dart';
import '../shortcuts/app_shortcuts.dart';
import 'cart.dart';
import 'pos_actions.dart';
import 'pos_providers.dart';
import 'product_hit_tile.dart';

/// Point of sale. Search is live (P4-02); cart, payment and the sale itself
/// arrive in P4-03..P4-07.
class PosScreen extends ConsumerWidget {
  const PosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shiftAsync = ref.watch(currentShiftProvider);
    return shiftAsync.when(
      loading: () => const Center(child: Text('جارٍ التحميل...')),
      error: (e, _) => Center(child: Text('خطأ: $e')),
      data: (shift) => shift == null
          ? _NeedShift(
              onGo: () =>
                  ref.read(homeTabProvider.notifier).select(HomeTab.shift),
            )
          : const _PosBody(),
    );
  }
}

class _NeedShift extends StatelessWidget {
  const _NeedShift({required this.onGo});

  final VoidCallback onGo;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'افتح وردية أولاً',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'لا يمكن البيع بدون وردية مفتوحة.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  key: const Key('goto_shift_button'),
                  onPressed: onGo,
                  child: const Text('الذهاب إلى الوردية'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PosBody extends ConsumerStatefulWidget {
  const _PosBody();

  @override
  ConsumerState<_PosBody> createState() => _PosBodyState();
}

class _PosBodyState extends ConsumerState<_PosBody> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _pick(ProductHit hit) {
    addHitToCart(context, ref, hit);
    _search.clear();
    ref.read(posQueryProvider.notifier).set('');
    setState(() => _query = '');
    ref.read(posSearchFocusNodeProvider).requestFocus();
  }

  /// Enter (a barcode scanner ends with it): pick the best match.
  Future<void> _submit() async {
    final q = _query.trim();
    if (q.isEmpty) return;
    final hits = await ref.read(posSearchProvider(q).future);
    if (!mounted) return;
    if (hits.isEmpty) {
      showSnack(context, 'لا توجد نتائج مطابقة');
      return;
    }
    _pick(hits.first);
  }

  @override
  Widget build(BuildContext context) {
    final focusNode = ref.watch(posSearchFocusNodeProvider);
    final cart = ref.watch(cartProvider);
    final q = _query.trim();
    final results = q.isEmpty ? null : ref.watch(posSearchProvider(q));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Focus(
            // Tab inside the search field switches the unit of the selected
            // cart line instead of moving focus away (barcode-scanner flow).
            canRequestFocus: false,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.tab &&
                  !ref.read(cartProvider).isEmpty) {
                toggleSelectedUnit(context, ref);
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              key: const Key('pos_search_field'),
              controller: _search,
              focusNode: focusNode,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'ابحث بالباركود أو الاسم أو المادة الفعالة (F1)',
              ),
              onChanged: (v) {
                ref.read(posQueryProvider.notifier).set(v);
                setState(() => _query = v);
              },
              onSubmitted: (_) => _submit(),
            ),
          ),
          if (results != null)
            results.when(
              loading: () => const SizedBox.shrink(),
              error: (e, _) => Text('خطأ: $e'),
              data: (hits) => hits.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('لا توجد نتائج مطابقة'),
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: Card(
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final h in hits)
                              ProductHitTile(hit: h, onTap: () => _pick(h)),
                          ],
                        ),
                      ),
                    ),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _CartList(cart: cart)),
                const SizedBox(width: 12),
                SizedBox(
                  width: 280,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MoneyRow('الإجمالي', cart.total, key: const Key('pos_total')),
                          const Spacer(),
                          FilledButton(
                            key: const Key('pos_pay_button'),
                            onPressed: cart.isEmpty
                                ? null
                                : () => payFlow(context, ref),
                            child: const Text('دفع (F8)'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            shortcutLegend,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _CartList extends ConsumerWidget {
  const _CartList({required this.cart});

  final CartState cart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (cart.isEmpty) {
      return const Card(child: Center(child: Text('السلة فارغة')));
    }
    final notifier = ref.read(cartProvider.notifier);
    return Card(
      child: ListView.separated(
        itemCount: cart.lines.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final l = cart.lines[i];
          final theme = Theme.of(context);
          return InkWell(
            key: Key('cart_row_$i'),
            onTap: () => notifier.select(i),
            child: Container(
              color: i == cart.selected
                  ? theme.colorScheme.primary.withValues(alpha: 0.08)
                  : null,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.hit.product.name,
                            style: theme.textTheme.titleSmall),
                        Text(
                          l.hasPrice
                              ? '${formatAmount(l.unitPrice)} للـ${l.unit.name}'
                              : 'لا يوجد سعر لهذه الوحدة',
                          style: l.hasPrice
                              ? theme.textTheme.bodySmall
                              : theme.textTheme.bodySmall
                                  ?.copyWith(color: theme.colorScheme.error),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    flex: 0,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(children: [
                  TextButton(
                    key: Key('cart_unit_$i'),
                    onPressed: () {
                      final r = notifier.cycleUnit(i);
                      if (r == CartResult.stockLimit) {
                        showSnack(context, 'الكمية محدودة بالمخزون المتاح');
                      }
                    },
                    child: Text(l.unit.name),
                  ),
                  IconButton(
                    key: Key('cart_dec_$i'),
                    icon: const Text('−'),
                    onPressed: () => notifier.decrement(i),
                  ),
                  Text('${l.quantity}', key: Key('cart_qty_$i')),
                  IconButton(
                    key: Key('cart_inc_$i'),
                    icon: const Text('+'),
                    onPressed: () {
                      if (notifier.increment(i) == CartResult.stockLimit) {
                        showSnack(context, 'لا يوجد مخزون كافٍ');
                      }
                    },
                  ),
                  SizedBox(
                    width: 90,
                    child: Text(
                      formatAmount(l.lineTotal),
                      key: Key('cart_total_$i'),
                      textAlign: TextAlign.end,
                    ),
                  ),
                  IconButton(
                    key: Key('cart_remove_$i'),
                    icon: const Text('✕'),
                    onPressed: () => notifier.remove(i),
                  ),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
