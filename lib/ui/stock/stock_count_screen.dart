import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/stock_count_repository.dart';
import '../../domain/money.dart';
import '../../domain/search_text.dart';
import '../shift/shift_actions.dart';

String _date(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Periodic stock count (P5-04). Quantities are in the product's base
/// (smallest) unit.
class StockCountScreen extends ConsumerStatefulWidget {
  const StockCountScreen({super.key});

  @override
  ConsumerState<StockCountScreen> createState() => _StockCountScreenState();
}

class _StockCountScreenState extends ConsumerState<StockCountScreen> {
  StockCount? _count;
  List<CountLine> _lines = const [];
  final _controllers = <String, TextEditingController>{};
  final _filter = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _filter.dispose();
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _userId => ref.read(sessionProvider)?.user.id;

  Future<void> _load() async {
    final repo = ref.read(stockCountRepositoryProvider);
    final count = await repo.openCount();
    final lines = count == null ? const <CountLine>[] : await repo.lines(count.id);
    if (!mounted) return;
    setState(() {
      _count = count;
      _lines = lines;
      for (final l in lines) {
        _controllers.putIfAbsent(
          l.itemId,
          () => TextEditingController(text: l.counted?.toString() ?? ''),
        );
      }
      _loading = false;
    });
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(stockCountRepositoryProvider).start(userId: _userId);
      await _load();
    } on ArgumentError {
      _error = 'لا توجد أصناف في المخزون لجردها';
    } on Object catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _onCounted(CountLine line, String text) async {
    final repo = ref.read(stockCountRepositoryProvider);
    final v = text.trim().isEmpty ? null : parseAmount(text);
    if (text.trim().isNotEmpty && (v == null || v < 0)) return;
    await repo.setCounted(line.itemId, v);
    final fresh = await repo.lines(_count!.id);
    if (mounted) setState(() => _lines = fresh);
  }

  Future<void> _approve() async {
    final summary = summarizeCount(_lines);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _ApproveDialog(summary: summary),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(stockCountRepositoryProvider)
          .approve(_count!.id, userId: _userId);
      _controllers.clear();
      await _load();
      if (mounted) showSnack(context, 'تم اعتماد الجرد وتعديل المخزون');
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _cancel() async {
    await ref
        .read(stockCountRepositoryProvider)
        .cancel(_count!.id, userId: _userId);
    _controllers.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_count == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('الجرد الدوري', style: TextStyle(fontSize: 20)),
            const SizedBox(height: 8),
            const Text('يأخذ لقطة لكل التشغيلات الموجودة، تُدخل الكمية الفعلية، ثم تعتمد الفروق.'),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('count_start'),
              onPressed: _busy ? null : _start,
              child: const Text('بدء جرد جديد'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, key: const Key('count_error')),
              ),
          ],
        ),
      );
    }
    final q = normalizeSearch(_filter.text);
    final shown = [
      for (final l in _lines)
        if (q.isEmpty || normalizeSearch(l.productName).contains(q)) l,
    ];
    final summary = summarizeCount(_lines);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('جرد مفتوح', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 16),
              Expanded(
                child: TextField(
                  key: const Key('count_filter'),
                  controller: _filter,
                  decoration: const InputDecoration(
                    hintText: 'بحث باسم الصنف',
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                key: const Key('count_cancel'),
                onPressed: _busy ? null : _cancel,
                child: const Text('إلغاء الجرد'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('count_approve'),
                onPressed: _busy || summary.counted == 0 ? null : _approve,
                child: const Text('اعتماد'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'تم جرد ${summary.counted} من ${_lines.length} · '
            'نقص: ${formatAmount(summary.shortageValue)} · '
            'زيادة: ${formatAmount(summary.surplusValue)}',
            key: const Key('count_summary'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, key: const Key('count_error')),
            ),
          const Divider(),
          Expanded(
            child: ListView.builder(
              itemCount: shown.length,
              itemBuilder: (_, i) {
                final l = shown[i];
                final d = l.diff;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text('${l.productName}\nتشغيلة ${l.batchNumber} · ${_date(l.expiry)}'),
                      ),
                      Expanded(child: Text('المتوقع ${l.expected}')),
                      SizedBox(
                        width: 100,
                        child: TextField(
                          key: Key('count_in_${l.itemId}'),
                          controller: _controllers[l.itemId],
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            hintText: 'الفعلي',
                            isDense: true,
                          ),
                          onChanged: (t) => _onCounted(l, t),
                        ),
                      ),
                      SizedBox(
                        width: 150,
                        child: Text(
                          d == null
                              ? ''
                              : d == 0
                                  ? 'مطابق'
                                  : '${d > 0 ? '+' : ''}$d (${formatAmount(l.diffValue)})',
                          key: Key('count_diff_${l.itemId}'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ApproveDialog extends StatelessWidget {
  const _ApproveDialog({required this.summary});

  final CountSummary summary;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('اعتماد الجرد'),
      content: Text(
        'سيُعدَّل المخزون لـ ${summary.differing} تشغيلة.\n'
        'نقص: ${formatAmount(summary.shortageValue)}  ·  زيادة: ${formatAmount(summary.surplusValue)}\n'
        '${summary.uncounted > 0 ? 'ملاحظة: ${summary.uncounted} تشغيلة لم تُجرد وستُترك كما هي.\n' : ''}'
        'لا يمكن التراجع بعد الاعتماد.',
        key: const Key('count_dialog_text'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('رجوع'),
        ),
        FilledButton(
          key: const Key('count_dialog_ok'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('اعتماد'),
        ),
      ],
    );
  }
}
