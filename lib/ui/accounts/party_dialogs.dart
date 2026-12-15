import 'package:material_ui/material_ui.dart';

import '../../domain/money.dart';

typedef NewParty = ({String name, String phone, String extra});

/// New customer (extra = credit limit) or supplier (extra = notes).
/// The dialog owns its controllers, so they are disposed only after the
/// route has fully gone.
class NewPartyDialog extends StatefulWidget {
  const NewPartyDialog({super.key, required this.supplier});

  final bool supplier;

  @override
  State<NewPartyDialog> createState() => _NewPartyDialogState();
}

class _NewPartyDialogState extends State<NewPartyDialog> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _extra = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _extra.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.supplier ? 'مورد جديد' : 'عميل جديد'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('acc_new_name'),
            controller: _name,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'الاسم *'),
          ),
          TextField(
            key: const Key('acc_new_phone'),
            controller: _phone,
            decoration: const InputDecoration(labelText: 'الهاتف'),
          ),
          TextField(
            key: const Key('acc_new_extra'),
            controller: _extra,
            keyboardType: widget.supplier ? null : TextInputType.number,
            decoration: InputDecoration(
                labelText: widget.supplier ? 'ملاحظات' : 'حد الآجل (0 = بدون)'),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء')),
        FilledButton(
          key: const Key('acc_new_save'),
          onPressed: () {
            if (_name.text.trim().isEmpty) return;
            Navigator.of(context)
                .pop((name: _name.text, phone: _phone.text, extra: _extra.text));
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

/// Amount (+ method for customers) + note. [onSubmit] returns an error
/// message to show, or null on success (then the dialog closes).
class PayDialog extends StatefulWidget {
  const PayDialog({
    super.key,
    required this.title,
    required this.balance,
    required this.showMethod,
    required this.onSubmit,
  });

  final String title;
  final int balance;
  final bool showMethod;
  final Future<String?> Function(int amount, String method, String note) onSubmit;

  @override
  State<PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<PayDialog> {
  late final TextEditingController _amount =
      TextEditingController(text: widget.balance.toString());
  final _note = TextEditingController();
  String _method = 'cash';
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final v = parseAmount(_amount.text);
    if (v == null) {
      setState(() => _error = 'مبلغ غير صحيح');
      return;
    }
    final err = await widget.onSubmit(v, _method, _note.text);
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = err);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('الدين الحالي: ${formatAmount(widget.balance)}'),
          TextField(
            key: const Key('acc_amount'),
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'المبلغ'),
          ),
          if (widget.showMethod)
            DropdownButtonFormField<String>(
              key: const Key('acc_method'),
              initialValue: _method,
              decoration: const InputDecoration(labelText: 'طريقة الدفع'),
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('نقد (للدرج)')),
                DropdownMenuItem(value: 'bank', child: Text('بنك / تحويل')),
              ],
              onChanged: (v) => setState(() => _method = v ?? 'cash'),
            ),
          TextField(
            key: const Key('acc_note'),
            controller: _note,
            decoration: const InputDecoration(labelText: 'ملاحظة'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  key: const Key('acc_error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء')),
        FilledButton(
          key: const Key('acc_confirm'),
          onPressed: _submit,
          child: const Text('تأكيد'),
        ),
      ],
    );
  }
}
