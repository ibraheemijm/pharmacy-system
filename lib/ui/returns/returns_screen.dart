import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/sale_repository.dart';
import '../../data/repositories/shift_repository.dart';
import '../../domain/money.dart';
import '../pos/pos_actions.dart' show printInvoice;
import '../pos/pos_providers.dart';
import '../products/products_providers.dart';

/// Customer returns (P4-08): find the invoice, choose quantities, confirm.
class ReturnsScreen extends ConsumerStatefulWidget {
  const ReturnsScreen({super.key});

  @override
  ConsumerState<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends ConsumerState<ReturnsScreen> {
  final _number = TextEditingController();
  final _reason = TextEditingController();
  final _qty = <String, TextEditingController>{};
  InvoiceDetails? _details;
  String? _error;
  String? _success;

  @override
  void dispose() {
    _number.dispose();
    _reason.dispose();
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _find() async {
    setState(() {
      _error = null;
      _success = null;
    });
    final d = await ref.read(saleRepositoryProvider).findInvoice(_number.text);
    if (!mounted) return;
    setState(() {
      _details = d;
      for (final c in _qty.values) {
        c.dispose();
      }
      _qty.clear();
      if (d == null) _error = 'لم أجد فاتورة بهذا الرقم';
    });
  }

  Future<void> _confirm() async {
    final d = _details;
    final shift = await ref.read(currentShiftProvider.future);
    final session = ref.read(sessionProvider);
    if (d == null || session == null) return;
    if (shift == null) {
      setState(() => _error = 'افتح وردية أولاً');
      return;
    }
    final lines = <ReturnLineInput>[];
    for (final r in d.items) {
      final text = _qty[r.item.id]?.text.trim() ?? '';
      if (text.isEmpty) continue;
      final units = parseAmount(text);
      if (units == null) {
        setState(() => _error = 'كمية «${r.productName}» غير صحيحة');
        return;
      }
      if (units > 0) {
        lines.add(ReturnLineInput(r.item.id, units * r.item.unitFactor));
      }
    }
    try {
      final ret = await ref.read(saleRepositoryProvider).returnItems(
            invoiceId: d.invoice.id,
            shiftId: shift.id,
            userId: session.user.id,
            lines: lines,
            reason: _reason.text,
          );
      ref.invalidate(posSearchProvider);
      ref.invalidate(productsListProvider);
      ref.invalidate(shiftFiguresProvider);
      final fresh =
          await ref.read(saleRepositoryProvider).findInvoice(d.invoice.invoiceNumber);
      if (!mounted) return;
      setState(() {
        _error = null;
        _success = 'تم الإرجاع — قيمة المرتجع ${formatAmount(ret.totalRefund)}';
        _details = fresh;
        for (final c in _qty.values) {
          c.dispose();
        }
        _qty.clear();
        _reason.clear();
      });
    } on InvalidReturnException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on ShiftNotOpenException {
      ref.invalidate(currentShiftProvider);
      if (mounted) setState(() => _error = 'الوردية مغلقة');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _details;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('مرتجع مبيعات', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('ret_number'),
                  controller: _number,
                  decoration: const InputDecoration(
                      labelText: 'رقم الفاتورة (مثال: INV-000012 أو 12)'),
                  onSubmitted: (_) => _find(),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                key: const Key('ret_search'),
                onPressed: _find,
                child: const Text('بحث'),
              ),
            ],
          ),
          if (d != null) ...[
            const SizedBox(height: 16),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                key: const Key('ret_print'),
                onPressed: () => printInvoice(context, ref, d.invoice.id),
                child: const Text('طباعة الفاتورة'),
              ),
            ),
            Text('فاتورة ${d.invoice.invoiceNumber} · الإجمالي '
                '${formatAmount(d.invoice.total)}'
                '${d.invoice.dueAmount > 0 ? ' · آجل ${formatAmount(d.invoice.dueAmount)}' : ''}'),
            const SizedBox(height: 8),
            for (var i = 0; i < d.items.length; i++) _itemRow(i, d.items[i]),
            const SizedBox(height: 8),
            TextField(
              key: const Key('ret_reason'),
              controller: _reason,
              decoration: const InputDecoration(labelText: 'سبب الإرجاع'),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton(
                key: const Key('ret_confirm'),
                onPressed: _confirm,
                child: const Text('تأكيد الإرجاع'),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!,
                key: const Key('ret_error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          if (_success != null) ...[
            const SizedBox(height: 12),
            Text(_success!, key: const Key('ret_success')),
          ],
        ],
      ),
    );
  }

  Widget _itemRow(int i, ReturnableItem r) {
    final factor = r.item.unitFactor;
    final sold = r.item.quantityUnits;
    final left = r.remainingBase ~/ factor;
    final ctrl = _qty.putIfAbsent(r.item.id, TextEditingController.new);
    return Card(
      key: Key('ret_item_$i'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.productName,
                      style: Theme.of(context).textTheme.titleSmall),
                  Text('بيع $sold ${r.item.unitName} · '
                      'المتبقي للإرجاع $left · '
                      'القيمة ${formatAmount(r.item.lineTotal)}'),
                ],
              ),
            ),
            SizedBox(
              width: 120,
              child: TextField(
                key: Key('ret_qty_$i'),
                controller: ctrl,
                enabled: left > 0,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'إرجاع (${r.item.unitName})'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
