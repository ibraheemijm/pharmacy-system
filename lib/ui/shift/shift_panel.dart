import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/auth/session.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/shift_repository.dart';
import '../../domain/money.dart';
import '../../domain/permissions.dart';
import 'shift_dialogs.dart';

String _hhmm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}

/// Open / close the shift and record drawer expenses.
///
/// All flows live here (not in the child cards) because the cards are
/// replaced when the shift opens or closes, while this widget stays mounted.
class ShiftPanel extends ConsumerWidget {
  const ShiftPanel({super.key});

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openShift(
    BuildContext context,
    WidgetRef ref,
    Session session,
  ) async {
    final cash = await showDialog<int>(
      context: context,
      builder: (_) => const OpenShiftDialog(),
    );
    if (cash == null) return;
    try {
      await ref
          .read(shiftRepositoryProvider)
          .openShift(userId: session.user.id, openingCash: cash);
    } on ShiftAlreadyOpenException {
      if (context.mounted) _snack(context, 'لديك وردية مفتوحة بالفعل');
    }
    ref.invalidate(currentShiftProvider);
  }

  Future<void> _addExpense(
    BuildContext context,
    WidgetRef ref,
    Session session,
    Shift shift,
  ) async {
    final input = await showDialog<ExpenseInput>(
      context: context,
      builder: (_) => const ExpenseDialog(),
    );
    if (input == null) return;
    try {
      await ref.read(expenseRepositoryProvider).add(
            shiftId: shift.id,
            category: input.category,
            amount: input.amount,
            note: input.note,
            userId: session.user.id,
          );
    } on ShiftNotOpenException {
      if (context.mounted) _snack(context, 'الوردية لم تعد مفتوحة');
      ref.invalidate(currentShiftProvider);
    }
    ref.invalidate(shiftFiguresProvider(shift.id));
    ref.invalidate(shiftExpensesProvider(shift.id));
  }

  Future<void> _voidExpense(
    BuildContext context,
    WidgetRef ref,
    Session session,
    Shift shift,
    Expense expense,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء المصروف'),
        content: Text('إلغاء مصروف ${expense.category} بقيمة '
            '${formatAmount(expense.amount)}؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            key: const Key('confirm_void_button'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('إلغاء المصروف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(expenseRepositoryProvider).voidExpense(
            expenseId: expense.id,
            userId: session.user.id,
          );
    } on ShiftNotOpenException {
      if (context.mounted) _snack(context, 'الوردية لم تعد مفتوحة');
      ref.invalidate(currentShiftProvider);
    }
    ref.invalidate(shiftFiguresProvider(shift.id));
    ref.invalidate(shiftExpensesProvider(shift.id));
  }

  Future<void> _closeShift(
    BuildContext context,
    WidgetRef ref,
    Session session,
    Shift shift,
  ) async {
    final input = await showDialog<CloseInput>(
      context: context,
      builder: (_) => const CloseShiftDialog(),
    );
    if (input == null) return;
    ShiftClosing? closing;
    try {
      closing = await ref.read(shiftRepositoryProvider).closeShift(
            shiftId: shift.id,
            countedCash: input.countedCash,
            closedByUserId: session.user.id,
            notes: input.notes,
          );
    } on HeldInvoicesException catch (e) {
      if (context.mounted) {
        _snack(context,
            'توجد ${e.count} فاتورة معلّقة. أكملها أو ألغها قبل إغلاق الوردية');
      }
      return;
    } on ShiftNotOpenException {
      if (context.mounted) _snack(context, 'الوردية مغلقة بالفعل');
    }
    ref.invalidate(currentShiftProvider);
    if (closing != null && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => ShiftReportDialog(closing: closing!),
      );
    }
  }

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
                    onOpen: () => _openShift(context, ref, session),
                  )
                : _OpenShiftCard(
                    shift: shift,
                    session: session,
                    onExpense: () => _addExpense(context, ref, session, shift),
                    onClose: () => _closeShift(context, ref, session, shift),
                    onVoidExpense: (e) =>
                        _voidExpense(context, ref, session, shift, e),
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
