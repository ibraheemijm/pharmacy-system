import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/auth/session.dart';
import '../../data/db/app_database.dart';
import '../../domain/money.dart';
import '../../domain/permissions.dart';
import 'shift_actions.dart';
import 'shift_dialogs.dart';

String _hhmm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}

/// The shift tab: open / close the shift and record drawer expenses.
/// The flows themselves live in shift_actions.dart (shared with F9).
class ShiftPanel extends ConsumerWidget {
  const ShiftPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session == null) return const SizedBox.shrink();
    final shiftAsync = ref.watch(currentShiftProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: shiftAsync.when(
            loading: () => const Text('جارٍ التحميل...'),
            error: (e, _) => Text('خطأ: $e'),
            data: (shift) => shift == null
                ? _NoShiftCard(
                    canOpen: session.can(Perm.shiftOpen),
                    onOpen: () => openShiftFlow(context, ref, session),
                  )
                : _OpenShiftCard(
                    shift: shift,
                    session: session,
                    onExpense: () =>
                        addExpenseFlow(context, ref, session, shift),
                    onClose: () => closeShiftFlow(context, ref, session, shift),
                    onVoidExpense: (e) =>
                        voidExpenseFlow(context, ref, session, shift, e),
                  ),
          ),
        ),
      ),
    );
  }
}

class _NoShiftCard extends StatelessWidget {
  const _NoShiftCard({required this.canOpen, required this.onOpen});

  final bool canOpen;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'لا توجد وردية مفتوحة',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              canOpen
                  ? 'افتح وردية لبدء البيع'
                  : 'ليس لديك صلاحية فتح وردية',
              textAlign: TextAlign.center,
            ),
            if (canOpen) ...[
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('open_shift_button'),
                onPressed: onOpen,
                child: const Text('فتح وردية'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OpenShiftCard extends ConsumerWidget {
  const _OpenShiftCard({
    required this.shift,
    required this.session,
    required this.onExpense,
    required this.onClose,
    required this.onVoidExpense,
  });

  final Shift shift;
  final Session session;
  final VoidCallback onExpense;
  final VoidCallback onClose;
  final void Function(Expense) onVoidExpense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final figures = ref.watch(shiftFiguresProvider(shift.id));
    final expenses = ref.watch(shiftExpensesProvider(shift.id));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'الوردية مفتوحة',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text('بدأت الساعة ${_hhmm(shift.openedAt)}'),
            const Divider(),
            figures.when(
              loading: () => const SizedBox.shrink(),
              error: (e, _) => Text('خطأ: $e'),
              data: (f) => Column(
                children: [
                  MoneyRow('الرصيد الافتتاحي', f.openingCash),
                  MoneyRow('عدد الفواتير', f.salesCount),
                  MoneyRow('إجمالي المبيعات', f.salesTotal),
                  MoneyRow('المصروفات', f.expenses),
                  // Blind count: only users with shift.view_all see this.
                  if (session.can(Perm.shiftViewAll))
                    MoneyRow('المتوقع في الدرج', f.expectedCash),
                ],
              ),
            ),
            expenses.when(
              loading: () => const SizedBox.shrink(),
              error: (e, _) => Text('خطأ: $e'),
              data: (list) => Column(
                children: [
                  for (final e in list)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.category),
                      subtitle: (e.note == null || e.note!.isEmpty)
                          ? null
                          : Text(e.note!),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(formatAmount(e.amount)),
                          const SizedBox(width: 8),
                          TextButton(
                            key: Key('void_expense_${e.id}'),
                            onPressed: () => onVoidExpense(e),
                            child: const Text('إلغاء'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (session.can(Perm.expenseCreate))
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('expense_button'),
                      onPressed: onExpense,
                      child: const Text('تسجيل مصروف'),
                    ),
                  ),
                if (session.can(Perm.expenseCreate) &&
                    session.can(Perm.shiftClose))
                  const SizedBox(width: 12),
                if (session.can(Perm.shiftClose))
                  Expanded(
                    child: FilledButton(
                      key: const Key('close_shift_button'),
                      onPressed: onClose,
                      child: const Text('إغلاق الوردية'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
