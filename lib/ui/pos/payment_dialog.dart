import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/customer_repository.dart';
import '../../domain/invoice_math.dart';
import '../../domain/money.dart';
import '../../domain/payment_plan.dart';
import '../../domain/permissions.dart';
import '../accounts/party_dialogs.dart';
import 'cart.dart';

/// F8: discount, cash/bank split, optional customer and credit.
/// Pops a valid [PaymentPlan].
class PaymentDialog extends ConsumerStatefulWidget {
  const PaymentDialog({super.key, required this.cart});

  final CartState cart;

  @override
  ConsumerState<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends ConsumerState<PaymentDialog> {
  final _discount = TextEditingController();
  final _percent = TextEditingController();
  final _cash = TextEditingController();
  final _bank = TextEditingController();
  final _customerQuery = TextEditingController();
  CustomerInfo? _customer;
  List<CustomerInfo> _found = const [];

  late final List<LineInput> _lines = [
    for (final l in widget.cart.lines)
      LineInput(unitPrice: l.unitPrice, quantityUnits: l.quantity),
  ];

  @override
  void dispose() {
    _discount.dispose();
    _percent.dispose();
    _cash.dispose();
    _bank.dispose();
    _customerQuery.dispose();
    super.dispose();
  }

  int get _subtotal => widget.cart.total;

  int get _discountValue => parseAmount(_discount.text) ?? 0;

  /// Empty cash and bank means "all of it in cash".
  int get _cashTendered {
    final t = _cash.text.trim();
    if (t.isEmpty) {
      return _bank.text.trim().isEmpty
          ? (_subtotal - _discountValue).clamp(0, _subtotal)
          : 0;
    }
    return parseAmount(t) ?? 0;
  }

  bool get _inputsParse =>
      (_discount.text.trim().isEmpty || parseAmount(_discount.text) != null) &&
      (_cash.text.trim().isEmpty || parseAmount(_cash.text) != null) &&
      (_bank.text.trim().isEmpty || parseAmount(_bank.text) != null);

  PaymentCheck get _check => _inputsParse
      ? checkPayment(
          lines: _lines,
          discount: _discountValue,
          cashTendered: _cashTendered,
          bank: parseAmount(_bank.text) ?? 0,
          customerId: _customer?.customer.id,
          customerCreditLimit: _customer?.customer.creditLimit ?? 0,
          customerBalance: _customer?.balance ?? 0,
        )
      : const PaymentCheck.fail('رقم غير صحيح');

  void _percentChanged(String v) {
    final pct = parseAmount(v);
    if (pct != null && pct <= 100) {
      _discount.text = percentDiscount(_subtotal, pct).toString();
    }
    setState(() {});
  }

  Future<void> _search(String q) async {
    final r = await ref.read(customerRepositoryProvider).search(q, limit: 6);
    if (mounted) setState(() => _found = r);
  }

  Future<void> _newCustomer() async {
    final p = await showDialog<NewParty>(
      context: context,
      builder: (_) => const NewPartyDialog(supplier: false),
    );
    if (p == null) return;
    final c = await ref.read(customerRepositoryProvider).create(
          name: p.name,
          phone: p.phone,
          creditLimit: parseAmount(p.extra) ?? 0,
          userId: ref.read(sessionProvider)?.user.id,
        );
    final info = await ref.read(customerRepositoryProvider).byId(c.id);
    if (mounted) setState(() => _customer = info);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final canDiscount = session?.can(Perm.saleDiscount) ?? false;
    final canCreateCustomer = session?.can(Perm.customerManage) ?? false;
    final check = _check;
    final plan = check.plan;
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text('الدفع'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('المجموع: ${formatAmount(_subtotal)}',
                  key: const Key('pay_subtotal')),
              if (canDiscount)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('pay_discount'),
                        controller: _discount,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'خصم (مبلغ)'),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        key: const Key('pay_discount_pct'),
                        controller: _percent,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'أو نسبة %'),
                        onChanged: _percentChanged,
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('pay_cash'),
                      controller: _cash,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'نقد مُستلَم',
                          helperText: 'فارغ = الإجمالي كاملاً نقداً'),
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) {
                        if (plan != null) Navigator.of(context).pop(plan);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('pay_bank'),
                      controller: _bank,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'بنك / تحويل'),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Text('العميل (للآجل)', style: theme.textTheme.titleSmall),
              if (_customer != null)
                ListTile(
                  key: const Key('pay_customer_chosen'),
                  dense: true,
                  title: Text(_customer!.customer.name),
                  subtitle: Text(
                      'عليه: ${formatAmount(_customer!.balance)} · حد الآجل: '
                      '${formatAmount(_customer!.customer.creditLimit)}'),
                  trailing: TextButton(
                    key: const Key('pay_customer_clear'),
                    onPressed: () => setState(() => _customer = null),
                    child: const Text('تغيير'),
                  ),
                )
              else ...[
                TextField(
                  key: const Key('pay_customer_search'),
                  controller: _customerQuery,
                  decoration: const InputDecoration(hintText: 'ابحث بالاسم أو الهاتف'),
                  onChanged: _search,
                ),
                for (final c in _found)
                  ListTile(
                    key: Key('pay_customer_${c.customer.id}'),
                    dense: true,
                    title: Text(c.customer.name),
                    subtitle: Text('عليه: ${formatAmount(c.balance)}'),
                    onTap: () => setState(() {
                      _customer = c;
                      _found = const [];
                      _customerQuery.clear();
                    }),
                  ),
                if (canCreateCustomer)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      key: const Key('pay_new_customer'),
                      onPressed: _newCustomer,
                      child: const Text('عميل جديد'),
                    ),
                  ),
              ],
              const Divider(height: 24),
              if (plan != null) ...[
                Text('الإجمالي بعد الخصم: ${formatAmount(plan.total)}',
                    key: const Key('pay_total')),
                Text('الباقي للزبون: ${formatAmount(plan.change)}',
                    key: const Key('pay_change')),
                Text('آجل: ${formatAmount(plan.due)}', key: const Key('pay_due')),
              ] else
                Text(
                  check.error ?? '',
                  key: const Key('pay_error'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('رجوع'),
        ),
        FilledButton(
          key: const Key('pay_confirm'),
          onPressed: plan == null ? null : () => Navigator.of(context).pop(plan),
          child: const Text('تأكيد'),
        ),
      ],
    );
  }
}
