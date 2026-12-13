import 'package:material_ui/material_ui.dart';

import '../../data/repositories/shift_repository.dart';
import '../../domain/expense_categories.dart';
import '../../domain/money.dart';
import '../../domain/shift_math.dart';

/// One label/value line with a formatted amount.
class MoneyRow extends StatelessWidget {
  const MoneyRow(this.label, this.value, {super.key});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label), Text(formatAmount(value))],
      ),
    );
  }
}

/// Asks for the opening cash. Pops the amount (int) or null.
class OpenShiftDialog extends StatefulWidget {
  const OpenShiftDialog({super.key});

  @override
  State<OpenShiftDialog> createState() => _OpenShiftDialogState();
}

class _OpenShiftDialogState extends State<OpenShiftDialog> {
  final _cash = TextEditingController(text: '0');
  String? _error;

  @override
  void dispose() {
    _cash.dispose();
    super.dispose();
  }

  void _submit() {
    final value = parseAmount(_cash.text);
    if (value == null) {
      setState(() => _error = 'أدخل مبلغاً صحيحاً (أرقام فقط)');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('فتح وردية'),
      content: TextField(
        key: const Key('opening_cash_field'),
        controller: _cash,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'الرصيد الافتتاحي في الدرج',
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('confirm_open_button'),
          onPressed: _submit,
          child: const Text('فتح'),
        ),
      ],
    );
  }
}

class ExpenseInput {
  const ExpenseInput(this.category, this.amount, this.note);

  final String category;
  final int amount;
  final String? note;
}

class ExpenseDialog extends StatefulWidget {
  const ExpenseDialog({super.key});

  @override
  State<ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<ExpenseDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _category = expenseCategories.first;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final value = parseAmount(_amount.text);
    if (value == null || value <= 0) {
      setState(() => _error = 'أدخل مبلغاً أكبر من صفر');
      return;
    }
    final note = _note.text.trim();
    Navigator.of(context)
        .pop(ExpenseInput(_category, value, note.isEmpty ? null : note));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تسجيل مصروف'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final c in expenseCategories)
                  ChoiceChip(
                    label: Text(c),
                    selected: _category == c,
                    onSelected: (_) => setState(() => _category = c),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('expense_amount_field'),
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: 'المبلغ', errorText: _error),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('expense_note_field'),
              controller: _note,
              decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('confirm_expense_button'),
          onPressed: _submit,
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

class CloseInput {
  const CloseInput(this.countedCash, this.notes);

  final int countedCash;
  final String? notes;
}

/// Blind count (D-020): the expected cash is NOT shown here.
class CloseShiftDialog extends StatefulWidget {
  const CloseShiftDialog({super.key});

  @override
  State<CloseShiftDialog> createState() => _CloseShiftDialogState();
}

class _CloseShiftDialogState extends State<CloseShiftDialog> {
  final _counted = TextEditingController();
  final _notes = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _counted.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    final value = parseAmount(_counted.text);
    if (value == null) {
      setState(() => _error = 'أدخل المبلغ المعدود (أرقام فقط)');
      return;
    }
    final notes = _notes.text.trim();
    Navigator.of(context).pop(CloseInput(value, notes.isEmpty ? null : notes));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إغلاق الوردية'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('عُدّ النقد الموجود في الدرج وأدخل المبلغ الفعلي.'),
            const SizedBox(height: 12),
            TextField(
              key: const Key('counted_cash_field'),
              controller: _counted,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'النقد المعدود',
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('close_notes_field'),
              controller: _notes,
              decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('confirm_close_button'),
          onPressed: _submit,
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}

class ShiftReportDialog extends StatelessWidget {
  const ShiftReportDialog({super.key, required this.closing});

  final ShiftClosing closing;

  @override
  Widget build(BuildContext context) {
    final f = closing.figures;
    final s = closing.summary;
    final scheme = Theme.of(context).colorScheme;
    final label = switch (s.outcome) {
      ShiftOutcome.balanced => 'مطابق',
      ShiftOutcome.shortage => 'عجز',
      ShiftOutcome.surplus => 'زيادة',
      null => '',
    };
    return AlertDialog(
      title: const Text('تقرير إغلاق الوردية'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MoneyRow('الرصيد الافتتاحي', f.openingCash),
            MoneyRow('المقبوض نقداً', f.cashReceived),
            MoneyRow('المرتجع نقداً', f.cashRefunded),
            MoneyRow('المصروفات', f.expenses),
            const Divider(),
            MoneyRow('المتوقع في الدرج', s.expectedCash),
            MoneyRow('المعدود', s.countedCash ?? 0),
            MoneyRow('الفرق', s.difference ?? 0),
            Text(
              label,
              key: const Key('report_outcome'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: s.outcome == ShiftOutcome.balanced
                    ? scheme.primary
                    : scheme.error,
              ),
            ),
            const Divider(),
            MoneyRow('تحويلات بنكية', f.bankNet),
            MoneyRow('عدد الفواتير', f.salesCount),
            MoneyRow('إجمالي المبيعات', f.salesTotal),
          ],
        ),
      ),
      actions: [
        FilledButton(
          key: const Key('report_ok_button'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('حسناً'),
        ),
      ],
    );
  }
}
