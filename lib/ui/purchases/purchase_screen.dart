import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/purchase_repository.dart';
import '../../domain/expiry_parse.dart';
import '../../domain/money.dart';
import '../pos/pos_providers.dart';
import '../products/products_providers.dart';

/// Product lookup used by the "add line" search box.
final purchaseProductSearchProvider =
    FutureProvider.autoDispose.family<List<ProductHit>, String>((ref, q) {
  if (q.trim().isEmpty) return Future.value(const <ProductHit>[]);
  return ref.watch(productRepositoryProvider).search(q, limit: 8);
});

class _Line {
  _Line(this.hit) : unitId = hit.units.first.id;

  final ProductHit hit;
  String unitId;
  final qty = TextEditingController(text: '1');
  final batch = TextEditingController();
  final expiry = TextEditingController();
  final cost = TextEditingController();

  void dispose() {
    qty.dispose();
    batch.dispose();
    expiry.dispose();
    cost.dispose();
  }
}

/// Goods receiving (P5-02): supplier, lines (product, unit, quantity, batch,
/// expiry, total cost) and what was paid now.
class PurchaseScreen extends ConsumerStatefulWidget {
  const PurchaseScreen({super.key});

  @override
  ConsumerState<PurchaseScreen> createState() => _PurchaseScreenState();
}

class _PurchaseScreenState extends ConsumerState<PurchaseScreen> {
  final _supplier = TextEditingController();
  final _invoice = TextEditingController();
  final _paid = TextEditingController();
  final _search = TextEditingController();
  final _lines = <_Line>[];
  String _query = '';
  String? _error;
  String? _success;
  bool _saving = false;

  @override
  void dispose() {
    _supplier.dispose();
    _invoice.dispose();
    _paid.dispose();
    _search.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  int get _total {
    var t = 0;
    for (final l in _lines) {
      t += parseAmount(l.cost.text) ?? 0;
    }
    return t;
  }

  void _addLine(ProductHit hit) {
    setState(() {
      _lines.add(_Line(hit));
      _search.clear();
      _query = '';
      _success = null;
    });
  }

  void _removeLine(int i) {
    final l = _lines.removeAt(i);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => l.dispose());
  }

  PurchaseInput? _build() {
    void fail(String m) => setState(() => _error = m);

    if (_supplier.text.trim().isEmpty) {
      fail('اسم المورد مطلوب');
      return null;
    }
    if (_lines.isEmpty) {
      fail('أضف صنفاً واحداً على الأقل');
      return null;
    }
    final lines = <PurchaseLineInput>[];
    for (final l in _lines) {
      final name = l.hit.product.name;
      final qty = parseAmount(l.qty.text);
      if (qty == null || qty <= 0) {
        fail('كمية «$name» غير صحيحة');
        return null;
      }
      if (l.batch.text.trim().isEmpty) {
        fail('رقم تشغيلة «$name» مطلوب');
        return null;
      }
      final expiry = parseExpiry(l.expiry.text);
      if (expiry == null) {
        fail('صلاحية «$name» غير صحيحة (مثال: 12/2027)');
        return null;
      }
      final cost = parseAmount(l.cost.text);
      if (cost == null) {
        fail('تكلفة «$name» غير صحيحة');
        return null;
      }
      lines.add(PurchaseLineInput(
        productId: l.hit.product.id,
        unitId: l.unitId,
        quantity: qty,
        batchNumber: l.batch.text,
        expiryDate: expiry,
        lineCost: cost,
      ));
    }
    final paidText = _paid.text.trim();
    final paid = paidText.isEmpty ? 0 : parseAmount(paidText);
    if (paid == null) {
      fail('المبلغ المدفوع غير صحيح');
      return null;
    }
    if (paid > _total) {
      fail('المدفوع أكبر من إجمالي الفاتورة');
      return null;
    }
    return PurchaseInput(
      supplierName: _supplier.text,
      invoiceNumber: _invoice.text,
      paidAmount: paid,
      lines: lines,
    );
  }

  Future<void> _save() async {
    setState(() {
      _error = null;
      _success = null;
    });
    final input = _build();
    if (input == null) return;
    setState(() => _saving = true);
    final userId = ref.read(sessionProvider)?.user.id;
    try {
      final result = await ref
          .read(purchaseRepositoryProvider)
          .receive(input, userId: userId);
      ref.invalidate(productsListProvider);
      ref.invalidate(posSearchProvider);
      if (!mounted) return;
      final old = List<_Line>.of(_lines);
      setState(() {
        _success =
            'تم استلام البضاعة — الإجمالي ${formatAmount(result.purchase.totalCost)}';
        _lines.clear();
        _invoice.clear();
        _paid.clear();
        _saving = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final l in old) {
          l.dispose();
        }
      });
    } on ArgumentError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.name == 'expiryDate'
            ? 'لا يمكن استلام صنف منتهي الصلاحية'
            : 'بيانات غير صحيحة: ${e.message}';
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hits = ref.watch(purchaseProductSearchProvider(_query));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('استلام بضاعة', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('pu_supplier'),
                  controller: _supplier,
                  decoration: const InputDecoration(labelText: 'المورد *'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const Key('pu_invoice'),
                  controller: _invoice,
                  decoration:
                      const InputDecoration(labelText: 'رقم فاتورة المورد'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('pu_product_search'),
            controller: _search,
            decoration:
                const InputDecoration(labelText: 'أضف صنفاً (بحث بالاسم أو الباركود)'),
            onChanged: (v) => setState(() => _query = v),
          ),
          hits.maybeWhen(
            data: (list) => Column(
              children: [
                for (final h in list)
                  ListTile(
                    key: Key('pu_hit_${h.product.id}'),
                    dense: true,
                    title: Text(h.product.name),
                    onTap: () => _addLine(h),
                  ),
              ],
            ),
            orElse: () => const SizedBox.shrink(),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _lines.length; i++) _lineCard(i),
          if (_lines.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text('لم تُضف أصناف بعد')),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'الإجمالي: ${formatAmount(_total)}',
                  key: const Key('pu_total'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  key: const Key('pu_paid'),
                  controller: _paid,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'المدفوع الآن (الباقي دَين على المورد)'),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              key: const Key('pu_error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (_success != null) ...[
            const SizedBox(height: 12),
            Text(_success!, key: const Key('pu_success')),
          ],
          const SizedBox(height: 16),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              key: const Key('pu_save'),
              onPressed: _saving ? null : _save,
              child: const Text('استلام وحفظ'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lineCard(int i) {
    final l = _lines[i];
    return Card(
      key: Key('pu_line_$i'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(l.hit.product.name,
                      style: Theme.of(context).textTheme.titleSmall),
                ),
                TextButton(
                  key: Key('pu_remove_$i'),
                  onPressed: () => _removeLine(i),
                  child: const Text('حذف'),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: Key('pu_qty_$i'),
                    controller: l.qty,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'الكمية'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: Key('pu_unit_$i'),
                    initialValue: l.unitId,
                    decoration: const InputDecoration(labelText: 'الوحدة'),
                    items: [
                      for (final u in l.hit.units)
                        DropdownMenuItem(value: u.id, child: Text(u.name)),
                    ],
                    onChanged: (v) => setState(() => l.unitId = v ?? l.unitId),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: Key('pu_batch_$i'),
                    controller: l.batch,
                    decoration: const InputDecoration(labelText: 'رقم التشغيلة'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: Key('pu_expiry_$i'),
                    controller: l.expiry,
                    decoration:
                        const InputDecoration(labelText: 'الصلاحية (12/2027)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: Key('pu_cost_$i'),
                    controller: l.cost,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'التكلفة الإجمالية'),
                    onChanged: (_) => setState(() {}),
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
