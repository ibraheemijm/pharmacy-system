import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/auth/session.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/shift_repository.dart';
import '../../domain/money.dart';
import '../../domain/permissions.dart';
import 'shift_dialogs.dart';

// Shift flows shared by the shift tab and the global shortcuts (F9).
// Pass a BuildContext that stays mounted while the flow runs (the shift tab or
// HomeShell), because the cards that trigger a flow are replaced when a shift
// opens or closes.

void showSnack(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(message),
    action: (actionLabel != null && onAction != null)
        ? SnackBarAction(label: actionLabel, onPressed: onAction)
        : null,
  ));
}

/// False (with a message) when the device clock looks set back (D-042).
/// Sales and shift opening wait for the owner to confirm the clock.
Future<bool> clockOkOrWarn(BuildContext context, WidgetRef ref) async {
  final c = await ref.read(clockGuardRepositoryProvider).check();
  if (!c.suspicious) return true;
  if (context.mounted) {
    showSnack(context, 'ساعة الجهاز متأخرة عن آخر نشاط: اطلب من المالك تأكيد الوقت');
  }
  return false;
}

Future<void> openShiftFlow(
  BuildContext context,
  WidgetRef ref,
  Session session,
) async {
  if (!await clockOkOrWarn(context, ref)) return;
  if (!context.mounted) return;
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
    if (context.mounted) showSnack(context, 'لديك وردية مفتوحة بالفعل');
  }
  ref.invalidate(currentShiftProvider);
}

Future<void> addExpenseFlow(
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
    if (context.mounted) showSnack(context, 'الوردية لم تعد مفتوحة');
    ref.invalidate(currentShiftProvider);
  }
  ref.invalidate(shiftFiguresProvider(shift.id));
  ref.invalidate(shiftExpensesProvider(shift.id));
}

Future<void> voidExpenseFlow(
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
    if (context.mounted) showSnack(context, 'الوردية لم تعد مفتوحة');
    ref.invalidate(currentShiftProvider);
  }
  ref.invalidate(shiftFiguresProvider(shift.id));
  ref.invalidate(shiftExpensesProvider(shift.id));
}

Future<void> closeShiftFlow(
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
      showSnack(context,
          'توجد ${e.count} فاتورة معلّقة. أكملها أو ألغها قبل إغلاق الوردية');
    }
    return;
  } on ShiftNotOpenException {
    if (context.mounted) showSnack(context, 'الوردية مغلقة بالفعل');
  }
  ref.invalidate(currentShiftProvider);
  if (closing != null && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (_) => ShiftReportDialog(closing: closing!),
    );
  }
}

/// F9: close the signed-in user's current shift, wherever they are.
Future<void> closeCurrentShiftFlow(BuildContext context, WidgetRef ref) async {
  final session = ref.read(sessionProvider);
  if (session == null) return;
  if (!session.can(Perm.shiftClose)) {
    showSnack(context, 'ليس لديك صلاحية إغلاق الوردية');
    return;
  }
  final shift = await ref.read(currentShiftProvider.future);
  if (!context.mounted) return;
  if (shift == null) {
    showSnack(context, 'لا توجد وردية لإغلاقها');
    return;
  }
  await closeShiftFlow(context, ref, session, shift);
}
