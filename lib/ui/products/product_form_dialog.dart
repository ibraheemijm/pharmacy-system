import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/product_repository.dart';
import '../../domain/money.dart';

/// One editable row of the unit ladder.
class _UnitRow {
  _UnitRow({this.id, String name = '', String factor = '', String price = ''})
      : name = TextEditingController(text: name),
        factor = TextEditingController(text: factor),
        price = TextEditingController(text: price);

  /// Existing unit id when editing; null for a new unit.
  final String? id;
  final TextEditingController name;
  final TextEditingController factor;
  final TextEditingController price;

  void dispose() {
    name.dispose();
    factor.dispose();
    price.dispose();
  }
}

/// Add / edit a product. Pops `true` after a successful save.
class ProductFormDialog extends ConsumerStatefulWidget {
  const ProductFormDialog({super.key, this.details});

  /// Null when adding a new product.
  final ProductDetails? details;

  @override
  ConsumerState<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<ProductFormDialog> {
  late final TextEditingController _name;
  late final TextEditingController _trade;
  late final TextEditingController _ingredient;
  late final TextEditingController _category;
  late final TextEditingController _dosage;
  late final TextEditingController _manufacturer;
  late final TextEditingController _minStock;
  late final TextEditingController _barcodes;
  late bool _rx;
  late bool _controlled;
  late bool _active;
  late List<_UnitRow> _units;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final d = widget.details;
    final p = d?.product;
    _name = TextEditingController(text: p?.name ?? '');
    _trade = TextEditingController(text: p?.tradeName ?? '');
    _ingredient = TextEditingController(text: p?.activeIngredient ?? '');
    _category = TextEditingController(text: p?.category ?? '');
    _dosage = TextEditingController(text: p?.dosageForm ?? '');
    _manufacturer = TextEditingController(text: p?.manufacturer ?? '');
    _minStock = TextEditingController(text: '${p?.minStock ?? 0}');
    _barcodes = TextEditingController(text: d?.barcodes.join('\n') ?? '');
    _rx = p?.requiresPrescription ?? false;
    _controlled = p?.isControlled ?? false;
    _active = p?.isActive ?? true;
    _units = d == null
        ? [_UnitRow(name: 'علبة', factor: '1')]
        : [
            // details.units is biggest first; the form lists the base unit first
            for (final u in d.units.reversed)
              _UnitRow(
                id: u.id,
                name: u.name,
                factor: '${u.factorToBase}',
                price: u.salePrice == null ? '' : '${u.salePrice}',
              ),
          ];
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _trade,
      _ingredient,
      _category,
      _dosage,
      _manufacturer,
      _minStock,
      _barcodes,
    ]) {
      c.dispose();
    }
    for (final r in _units) {
      r.dispose();
    }
    super.dispose();
  }

  // Old controllers are disposed after the frame so the TextFields that still
  // reference them are gone first.
  void _disposeLater(List<_UnitRow> rows) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final r in rows) {
        r.dispose();
      }
    });
  }

  void _applyTemplate(List<_UnitRow> rows) {
    final old = _units;
    setState(() => _units = rows);
    _disposeLater(old);
  }

  void _addUnit() => setState(() => _units.add(_UnitRow()));

  void _removeUnit(int i) {
    final row = _units[i];
    setState(() => _units.removeAt(i));
    _disposeLater([row]);
  }

  ProductInput? _buildInput() {
    String? fail(String message) {
      setState(() => _error = message);
      return null;
    }

    final name = _name.text.trim();
    if (name.isEmpty) {
      fail('اسم الصنف مطلوب');
      return null;
    }
    final minText = _minStock.text.trim();
    final minStock = minText.isEmpty ? 0 : parseAmount(minText);
    if (minStock == null) {
      fail('حد الطلب غير صحيح');
      return null;
    }

    final units = <UnitInput>[];
    final names = <String>{};
    final factors = <int>{};
    for (var i = 0; i < _units.length; i++) {
      final r = _units[i];
      final unitName = r.name.text.trim();
      if (unitName.isEmpty) {
        fail('اسم الوحدة مطلوب');
        return null;
      }
      final int? factor = i == 0 ? 1 : parseAmount(r.factor.text);
      if (factor == null || (i > 0 && factor < 2)) {
        fail('معامل الوحدة «$unitName» يجب أن يكون رقماً أكبر من 1');
        return null;
      }
      final priceText = r.price.text.trim();
      final price = priceText.isEmpty ? null : parseAmount(priceText);
      if (priceText.isNotEmpty && price == null) {
        fail('سعر الوحدة «$unitName» غير صحيح');
        return null;
      }
      if (!names.add(unitName) || !factors.add(factor)) {
        fail('لا تكرر اسم الوحدة أو معاملها');
        return null;
      }
      units.add(
        UnitInput(id: r.id, name: unitName, factor: factor, salePrice: price),
      );
    }

    return ProductInput(
      name: name,
      tradeName: _trade.text,
      activeIngredient: _ingredient.text,
      category: _category.text,
      dosageForm: _dosage.text,
      manufacturer: _manufacturer.text,
      requiresPrescription: _rx,
      isControlled: _controlled,
      minStock: minStock,
      isActive: _active,
      units: units,
      barcodes: _barcodes.text
          .split(RegExp(r'[\s,،;]+'))
          .where((b) => b.isNotEmpty)
          .toList(),
    );
  }

  Future<void> _save() async {
    final input = _buildInput();
    if (input == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(productRepositoryProvider);
    final userId = ref.read(sessionProvider)?.user.id;
    try {
      final d = widget.details;
      if (d == null) {
        await repo.create(input, userId: userId);
      } else {
        await repo.update(d.product.id, input, userId: userId);
      }
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on DuplicateBarcodeException catch (e) {
      _error = 'الباركود ${e.barcode} مستخدم لصنف آخر';
    } on ArgumentError catch (e) {
      _error = 'بيانات غير صحيحة: ${e.message}';
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _field(
    String key,
    TextEditingController c,
    String label, {
    TextInputType? type,
    int? maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        key: Key(key),
        controller: c,
        keyboardType: type,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.details != null;
    return AlertDialog(
      title: Text(editing ? 'تعديل صنف' : 'إضافة صنف'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field('pf_name', _name, 'اسم الصنف *'),
              _field('pf_trade', _trade, 'الاسم التجاري'),
              _field('pf_ingredient', _ingredient, 'المادة الفعالة'),
              _field('pf_category', _category, 'التصنيف'),
              _field('pf_dosage', _dosage, 'الشكل الدوائي (أقراص، شراب...)'),
              _field('pf_manufacturer', _manufacturer, 'الشركة المصنّعة'),
              _field('pf_min_stock', _minStock, 'حد إعادة الطلب (بالوحدة الأساسية)',
                  type: TextInputType.number),
              _field('pf_barcodes', _barcodes, 'الباركودات (واحد في كل سطر)',
                  maxLines: 3),
              SwitchListTile(
                key: const Key('pf_rx'),
                contentPadding: EdgeInsets.zero,
                title: const Text('يُصرف بوصفة طبية'),
                value: _rx,
                onChanged: (v) => setState(() => _rx = v),
              ),
              SwitchListTile(
                key: const Key('pf_controlled'),
                contentPadding: EdgeInsets.zero,
                title: const Text('دواء مراقب'),
                value: _controlled,
                onChanged: (v) => setState(() => _controlled = v),
              ),
              SwitchListTile(
                key: const Key('pf_active'),
                contentPadding: EdgeInsets.zero,
                title: const Text('فعّال (يظهر في البيع)'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              const Divider(),
              Text('الوحدات', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text(
                'الوحدة الأولى هي الأصغر (الأساسية) وتساوي 1. '
                'في الوحدات الأكبر اكتب كم وحدة أساسية تحتوي.',
              ),
              if (!editing) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(
                      key: const Key('pf_tpl_box'),
                      label: const Text('علبة فقط'),
                      onPressed: () => _applyTemplate(
                        [_UnitRow(name: 'علبة', factor: '1')],
                      ),
                    ),
                    ActionChip(
                      key: const Key('pf_tpl_full'),
                      label: const Text('علبة + شريط + حبة'),
                      onPressed: () => _applyTemplate([
                        _UnitRow(name: 'حبة', factor: '1'),
                        _UnitRow(name: 'شريط', factor: '10'),
                        _UnitRow(name: 'علبة', factor: '100'),
                      ]),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              for (var i = 0; i < _units.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: Key('pf_unit_name_$i'),
                          controller: _units[i].name,
                          decoration:
                              const InputDecoration(labelText: 'اسم الوحدة'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: Key('pf_unit_factor_$i'),
                          controller: _units[i].factor,
                          enabled: i != 0,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'تحتوي'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: Key('pf_unit_price_$i'),
                          controller: _units[i].price,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'سعر البيع'),
                        ),
                      ),
                      if (i > 0)
                        TextButton(
                          key: Key('pf_unit_remove_$i'),
                          onPressed: () => _removeUnit(i),
                          child: const Text('حذف'),
                        )
                      else
                        const SizedBox(width: 56),
                    ],
                  ),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  key: const Key('pf_add_unit'),
                  onPressed: _addUnit,
                  child: const Text('إضافة وحدة'),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('pf_error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('pf_save'),
          onPressed: _saving ? null : _save,
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
