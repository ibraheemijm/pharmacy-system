import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/report_repository.dart';
import '../../domain/money.dart';

String _date(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Owner dashboard, today by default (P8-02). Read-only.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late DateTime _day;
  DaySummary? _summary;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _day = DateTime(n.year, n.month, n.day);
    _load();
  }

  Future<void> _load() async {
    final s = await ref.read(reportRepositoryProvider).day(_day);
    if (mounted) setState(() => _summary = s);
  }

  void _move(int days) {
    setState(() {
      _day = DateTime(_day.year, _day.month, _day.day + days);
      _summary = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    final today = DateTime.now();
    final isToday = _day.year == today.year && _day.month == today.month && _day.day == today.day;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Row(
            children: [
              Text('لوحة المالك', style: Theme.of(context).textTheme.titleLarge),
              const Spacer(),
              IconButton(
                key: const Key('rep_next'),
                tooltip: 'اليوم التالي',
                onPressed: isToday ? null : () => _move(1),
                icon: const Icon(Icons.chevron_left),
              ),
              Text(isToday ? 'اليوم ${_date(_day)}' : _date(_day), key: const Key('rep_day')),
              IconButton(
                key: const Key('rep_prev'),
                tooltip: 'اليوم السابق',
                onPressed: () => _move(-1),
                icon: const Icon(Icons.chevron_right),
              ),
              IconButton(
                key: const Key('rep_refresh'),
                tooltip: 'تحديث',
                onPressed: _load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (s == null)
            const Center(child: CircularProgressIndicator())
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _card('sales', 'صافي المبيعات', s.profit.netSales, '${s.invoiceCount} فاتورة'),
                _card('gross', 'الربح الإجمالي', s.profit.grossProfit, 'المبيعات − التكلفة'),
                _card('net', 'صافي الربح', s.profit.netProfit, 'بعد المصروفات والإتلاف', strong: true),
                _card('cash_in', 'كاش مستلم', s.cashIn, 'مرتجع كاش: ${formatAmount(s.cashOut)}'),
                _card('bank', 'تحويلات بنكية (صافي)', s.bankNet, ''),
                _card('credit', 'بيع آجل اليوم', s.creditGiven, 'ديون جديدة على العملاء'),
                _card('refunds', 'مرتجعات المبيعات', s.refunds, ''),
                _card('expenses', 'مصروفات', s.profit.expenses, ''),
                _card('writeoffs', 'إتلاف وتالف (بالتكلفة)', s.profit.writeOffs, ''),
              ],
            ),
        ],
      ),
    );
  }

  Widget _card(String k, String title, int value, String note, {bool strong = false}) {
    return SizedBox(
      width: 230,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title),
              const SizedBox(height: 6),
              Text(
                formatAmount(value),
                key: Key('rep_$k'),
                style: TextStyle(fontSize: strong ? 26 : 22, fontWeight: FontWeight.bold),
              ),
              if (note.isNotEmpty) Text(note, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
