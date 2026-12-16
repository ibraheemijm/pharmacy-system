import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/expiry_writeoff_repository.dart';
import '../../domain/money.dart';
import '../shift/shift_actions.dart';

String _date(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Expired stock write-off (P5-05).
class ExpiredScreen extends ConsumerStatefulWidget {
  const ExpiredScreen({super.key});

  @override
  ConsumerState<ExpiredScreen> createState() => _ExpiredScreenState();
}

class _ExpiredScreenState extends ConsumerState<ExpiredScreen> {
  List<ExpiredBatch> _items = const [];
  final _selected = <String>{};
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await ref.read(expiryWriteoffRepositoryProvider).expired();
    if (!mounted) return;
    setState(() {
      _items = items;
      _selected
        ..clear()
        ..addAll(items.map((e) => e.batchId));
      _loading = false;
    });
  }

  int get _total => _items
      .where((e) => _selected.contains(e.batchId))
      .fold(0, (a, e) => a + e.cost);

  Future<void> _writeOff() async {
    final total = _total;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('إتلاف المنتهي'),
        content: Text(
          'سيُخرج ${_selected.length} تشغيلة من المخزون بقيمة ${formatAmount(total)} '
          '(تُسجَّل خسارة). لا يمكن التراجع.',
          key: const Key('exp_dialog_text'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            key: const Key('exp_dialog_ok'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إتلاف'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(expiryWriteoffRepositoryProvider).writeOff(
            _selected.toList(),
            userId: ref.read(sessionProvider)?.user.id,
          );
      await _load();
      if (mounted) showSnack(context, 'تم إتلاف المنتهي');
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_items.isEmpty) {
      return const Center(
        child: Text('لا توجد أصناف منتهية في المخزون', key: Key('exp_empty')),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('المنتهية الصلاحية', style: TextStyle(fontSize: 20)),
              const Spacer(),
              Text('القيمة المحددة: ${formatAmount(_total)}',
                  key: const Key('exp_total')),
              const SizedBox(width: 12),
              FilledButton(
                key: const Key('exp_writeoff'),
                onPressed: _busy || _selected.isEmpty ? null : _writeOff,
                child: const Text('إتلاف المحدد'),
              ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, key: const Key('exp_error')),
            ),
          const Divider(),
          Expanded(
            child: ListView(
              children: [
                for (final e in _items)
                  CheckboxListTile(
                    key: Key('exp_${e.batchId}'),
                    value: _selected.contains(e.batchId),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selected.add(e.batchId);
                      } else {
                        _selected.remove(e.batchId);
                      }
                    }),
                    title: Text(e.productName),
                    subtitle: Text(
                      'تشغيلة ${e.batchNumber} · انتهت ${_date(e.expiry)} · '
                      'الكمية ${e.qty} · القيمة ${formatAmount(e.cost)}',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
