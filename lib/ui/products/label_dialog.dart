import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repositories/product_repository.dart';
import '../../services/label_pdf.dart';
import '../../services/label_printer.dart';
import '../shift/shift_actions.dart';

/// Barcode labels for one product (P5-08). Owns its controller (D-032).
class LabelDialog extends ConsumerStatefulWidget {
  const LabelDialog({super.key, required this.details});

  final ProductDetails details;

  @override
  ConsumerState<LabelDialog> createState() => _LabelDialogState();
}

class _LabelDialogState extends ConsumerState<LabelDialog> {
  final _copies = TextEditingController(text: '1');
  LabelSize _size = labelSizes.first;
  late String _barcode = widget.details.barcodes.isEmpty
      ? ''
      : widget.details.barcodes.first;
  bool _withPrice = true;
  bool _busy = false;

  @override
  void dispose() {
    _copies.dispose();
    super.dispose();
  }

  int? get _price {
    // The label carries the price of the biggest unit (the pack).
    final u = widget.details.units;
    return u.isEmpty ? null : u.first.salePrice;
  }

  Future<void> _print() async {
    final n = int.tryParse(_copies.text.trim());
    if (n == null || n < 1 || n > 500) return;
    setState(() => _busy = true);
    final ok = await printLabels(
      [
        LabelData(
          name: widget.details.product.name,
          barcode: _barcode,
          price: _withPrice ? _price : null,
        ),
      ],
      _size,
      copies: n,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.pop(context);
    } else {
      showSnack(context, 'لم تتم الطباعة');
    }
  }

  @override
  Widget build(BuildContext context) {
    final codes = widget.details.barcodes;
    if (codes.isEmpty) {
      return AlertDialog(
        title: const Text('ملصق باركود'),
        content: const Text(
          'هذا الصنف بلا باركود. أضف باركوداً من نموذج تعديل الصنف أولاً.',
          key: Key('lbl_no_barcode'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      );
    }
    return AlertDialog(
      title: Text('ملصق: ${widget.details.product.name}'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButton<LabelSize>(
              key: const Key('lbl_size'),
              isExpanded: true,
              value: _size,
              items: [
                for (final s in labelSizes)
                  DropdownMenuItem(value: s, child: Text(s.name)),
              ],
              onChanged: (s) => setState(() => _size = s ?? _size),
            ),
            if (codes.length > 1)
              DropdownButton<String>(
                key: const Key('lbl_code'),
                isExpanded: true,
                value: _barcode,
                items: [
                  for (final c in codes) DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (c) => setState(() => _barcode = c ?? _barcode),
              ),
            TextField(
              key: const Key('lbl_copies'),
              controller: _copies,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'عدد النسخ (1–500)'),
            ),
            if (_price != null)
              CheckboxListTile(
                key: const Key('lbl_price'),
                value: _withPrice,
                onChanged: (v) => setState(() => _withPrice = v ?? true),
                title: const Text('طباعة السعر'),
                contentPadding: EdgeInsets.zero,
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('lbl_print'),
          onPressed: _busy ? null : _print,
          child: const Text('طباعة'),
        ),
      ],
    );
  }
}
