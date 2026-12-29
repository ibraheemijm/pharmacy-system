import '../theme/empty_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/shift_repository.dart';
import '../../data/repositories/supplier_repository.dart';
import '../../domain/money.dart';
import '../../domain/permissions.dart';
import '../shift/shift_actions.dart' show showSnack;
import 'party_dialogs.dart';

/// A row of either list: name, phone, balance (what is owed).
class _Row {
  const _Row(this.id, this.name, this.phone, this.balance);

  final String id;
  final String name;
  final String? phone;
  final int balance;
}

String _entryLabel(String type) => switch (type) {
      'invoice' => 'فاتورة',
      'payment' => 'تسديد',
      'return' => 'مرتجع',
      _ => 'تسوية',
    };

String _date(DateTime d) {
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

/// Customer debts (collect) and supplier debts (pay) with statements (P5-03).
class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  bool _suppliers = false;
  String _query = '';
  List<_Row> _rows = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = ref.read(sessionProvider);
      final canCustomers = s?.can(Perm.customerManage) ?? false;
      if (!canCustomers) _suppliers = true;
      _reload();
    });
  }

  Future<void> _reload() async {
    final List<_Row> rows;
    if (_suppliers) {
      final list = await ref.read(supplierRepositoryProvider).search(_query);
      rows = [
        for (final i in list)
          _Row(i.supplier.id, i.supplier.name, i.supplier.phone, i.balance),
      ];
    } else {
      final list =
          await ref.read(customerRepositoryProvider).search(_query, limit: 200);
      rows = [
        for (final i in list)
          _Row(i.customer.id, i.customer.name, i.customer.phone, i.balance),
      ];
      rows.sort((a, b) => b.balance.compareTo(a.balance));
    }
    if (mounted) setState(() => _rows = rows);
  }

  Future<void> _statement(_Row r) async {
    final entries = <({DateTime at, String type, int amount, String? note})>[];
    if (_suppliers) {
      for (final e in await ref.read(supplierRepositoryProvider).statement(r.id)) {
        entries.add((at: e.createdAt, type: e.type, amount: e.amount, note: e.note));
      }
    } else {
      for (final e in await ref.read(customerRepositoryProvider).statement(r.id)) {
        entries.add((at: e.createdAt, type: e.type, amount: e.amount, note: e.note));
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('كشف حساب ${r.name}'),
        content: SizedBox(
          width: 460,
          height: 360,
          child: entries.isEmpty
              ? const EmptyState('لا توجد حركات', icon: Icons.receipt_long_outlined)
              : ListView(
                  key: const Key('statement_list'),
                  children: [
                    for (final e in entries)
                      ListTile(
                        dense: true,
                        title: Text('${_entryLabel(e.type)} · ${_date(e.at)}'),
                        subtitle: e.note == null ? null : Text(e.note!),
                        trailing: Text(formatAmount(e.amount)),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  Future<void> _pay(_Row r) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => PayDialog(
        title: _suppliers ? 'دفع للمورد ${r.name}' : 'تسديد من ${r.name}',
        balance: r.balance,
        showMethod: !_suppliers,
        onSubmit: (amount, method, note) async {
          final userId = ref.read(sessionProvider)?.user.id;
          try {
            if (_suppliers) {
              await ref.read(supplierRepositoryProvider).pay(r.id,
                  amount: amount, note: note, userId: userId);
            } else {
              final shift = await ref.read(currentShiftProvider.future);
              if (shift == null) return 'افتح وردية أولاً';
              await ref.read(customerRepositoryProvider).receivePayment(
                    r.id,
                    amount: amount,
                    shiftId: shift.id,
                    method: method,
                    note: note,
                    userId: userId,
                  );
              ref.invalidate(shiftFiguresProvider);
            }
            return null;
          } on InvalidPaymentException catch (e) {
            return e.message;
          } on ShiftNotOpenException {
            return 'الوردية مغلقة';
          }
        },
      ),
    );
    await _reload();
  }

  Future<void> _add() async {
    final p = await showDialog<NewParty>(
      context: context,
      builder: (_) => NewPartyDialog(supplier: _suppliers),
    );
    if (p == null) return;
    final userId = ref.read(sessionProvider)?.user.id;
    if (_suppliers) {
      await ref.read(supplierRepositoryProvider).create(
          name: p.name, phone: p.phone, notes: p.extra, userId: userId);
    } else {
      await ref.read(customerRepositoryProvider).create(
          name: p.name,
          phone: p.phone,
          creditLimit: parseAmount(p.extra) ?? 0,
          userId: userId);
    }
    if (mounted) showSnack(context, 'تمت الإضافة');
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final canCustomers = session?.can(Perm.customerManage) ?? false;
    final canSuppliers = session?.can(Perm.supplierManage) ?? false;
    final total = _rows.fold<int>(0, (s, r) => s + (r.balance > 0 ? r.balance : 0));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (canCustomers && canSuppliers)
                SegmentedButton<bool>(
                  key: const Key('acc_toggle'),
                  segments: const [
                    ButtonSegment(value: false, label: Text('العملاء')),
                    ButtonSegment(value: true, label: Text('الموردون')),
                  ],
                  selected: {_suppliers},
                  onSelectionChanged: (v) {
                    setState(() => _suppliers = v.first);
                    _reload();
                  },
                ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const Key('acc_search'),
                  decoration: const InputDecoration(hintText: 'ابحث بالاسم أو الهاتف'),
                  onChanged: (v) {
                    _query = v;
                    _reload();
                  },
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                key: const Key('acc_add'),
                onPressed: _add,
                child: Text(_suppliers ? 'إضافة مورد' : 'إضافة عميل'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _suppliers
                ? 'إجمالي ما علينا للموردين: ${formatAmount(total)}'
                : 'إجمالي ديون العملاء: ${formatAmount(total)}',
            key: const Key('acc_total'),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _rows.isEmpty
                ? const EmptyState('لا توجد حسابات', icon: Icons.groups_outlined)
                : Card(
                    child: ListView.builder(
                      itemCount: _rows.length,
                      itemBuilder: (context, i) {
                        final r = _rows[i];
                        return ListTile(
                          key: Key('acc_row_$i'),
                          title: Text(r.name),
                          subtitle: r.phone == null ? null : Text(r.phone!),
                          onTap: () => _statement(r),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(formatAmount(r.balance), key: Key('acc_balance_$i')),
                              const SizedBox(width: 8),
                              TextButton(
                                key: Key('acc_pay_$i'),
                                onPressed: r.balance > 0 ? () => _pay(r) : null,
                                child: Text(_suppliers ? 'دفع' : 'تسديد'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
