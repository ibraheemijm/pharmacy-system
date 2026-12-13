import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../home/home_tab.dart';
import '../shift/shift_dialogs.dart';
import '../shortcuts/app_shortcuts.dart';
import 'pos_providers.dart';

/// Point of sale. P4-01 is the skeleton: search bar, empty cart, totals panel
/// and the shortcut legend. Search, cart and payment arrive in P4-02..P4-07.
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

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final focusNode = ref.watch(posSearchFocusNodeProvider);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('pos_search_field'),
            controller: _search,
            focusNode: focusNode,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'ابحث بالباركود أو الاسم أو المادة الفعالة (F1)',
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Expanded(
                  child: Card(child: Center(child: Text('السلة فارغة'))),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 280,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const MoneyRow('الإجمالي', 0),
                          const Spacer(),
                          FilledButton(
                            key: const Key('pos_pay_button'),
                            onPressed: null,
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
