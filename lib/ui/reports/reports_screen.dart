import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/report_repository.dart';
import '../../data/repositories/expiry_writeoff_repository.dart';
import '../../data/repositories/shortage_repository.dart';
import '../../domain/expiry_radar.dart';
import '../../domain/money.dart';
import '../theme/app_colors.dart';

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
  List<int>? _week;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _day = DateTime(n.year, n.month, n.day);
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(reportRepositoryProvider);
    final s = await repo.day(_day);
    final week = <int>[];
    for (var i = 6; i >= 0; i--) {
      final d = DateTime(_day.year, _day.month, _day.day - i);
      week.add((await repo.day(d)).profit.netSales);
    }
    if (mounted) {
      setState(() {
        _summary = s;
        _week = week;
      });
    }
  }

  void _move(int days) {
    setState(() {
      _day = DateTime(_day.year, _day.month, _day.day + days);
      _summary = null;
      _week = null;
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
                _card('sales', 'صافي المبيعات', s.profit.netSales, '${s.invoiceCount} فاتورة', icon: Icons.point_of_sale, color: AppColors.primary),
                _card('gross', 'الربح الإجمالي', s.profit.grossProfit, 'المبيعات − التكلفة', icon: Icons.trending_up, color: AppColors.primary),
                _card('net', 'صافي الربح', s.profit.netProfit, 'بعد المصروفات والإتلاف', strong: true, icon: Icons.savings_outlined, color: AppColors.primary),
                _card('cash_in', 'كاش مستلم', s.cashIn, 'مرتجع كاش: ${formatAmount(s.cashOut)}', icon: Icons.payments_outlined, color: const Color(0xFF0369A1)),
                _card('bank', 'تحويلات بنكية (صافي)', s.bankNet, '', icon: Icons.account_balance_outlined, color: const Color(0xFF0369A1)),
                _card('credit', 'بيع آجل اليوم', s.creditGiven, 'ديون جديدة على العملاء', icon: Icons.receipt_long_outlined, color: AppColors.warning),
                _card('refunds', 'مرتجعات المبيعات', s.refunds, '', icon: Icons.assignment_return_outlined, color: AppColors.warning),
                _card('expenses', 'مصروفات', s.profit.expenses, '', icon: Icons.outbox_outlined, color: AppColors.danger),
                _card('writeoffs', 'إتلاف وتالف (بالتكلفة)', s.profit.writeOffs, '', icon: Icons.delete_sweep_outlined, color: AppColors.danger),
              ],
            ),
          if (_week != null) ...[
            const SizedBox(height: 20),
            WeekChart(values: _week!, last: _day),
          ],
          const SizedBox(height: 20),
          const PeriodSection(),
          const SizedBox(height: 20),
          const BalancesSection(),
          const SizedBox(height: 20),
          ShiftAuditSection(day: _day),
          const SizedBox(height: 20),
          const RadarSection(),
        ],
      ),
    );
  }

  Widget _card(String k, String title, int value, String note,
      {bool strong = false, required IconData icon, required Color color}) {
    return SizedBox(
      width: 230,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 18, color: color),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(title)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                formatAmount(value),
                key: Key('rep_$k'),
                style: TextStyle(
                  fontSize: strong ? 28 : 22,
                  fontWeight: FontWeight.bold,
                  color: strong ? color : null,
                ),
              ),
              if (note.isNotEmpty)
                Text(note,
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF64748B))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Net sales of the 7 days ending at [last], drawn without a chart package.
class WeekChart extends StatelessWidget {
  const WeekChart({super.key, required this.values, required this.last});

  final List<int> values;
  final DateTime last;

  @override
  Widget build(BuildContext context) {
    final max = values.fold<int>(0, (a, v) => v > a ? v : a);
    return Card(
      key: const Key('rep_week_chart'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('صافي المبيعات لآخر 7 أيام',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            SizedBox(
              height: 150,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < values.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(formatAmount(values[i]),
                                style: const TextStyle(fontSize: 11)),
                            const SizedBox(height: 4),
                            Container(
                              height: max == 0
                                  ? 3
                                  : 3 + 90 * (values[i] / max),
                              decoration: BoxDecoration(
                                color: i == values.length - 1
                                    ? AppColors.primary
                                    : AppColors.primary
                                        .withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              () {
                                final d = DateTime(last.year, last.month,
                                    last.day - (values.length - 1 - i));
                                return '${d.day}/${d.month}';
                              }(),
                              style: const TextStyle(
                                  fontSize: 11, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Expiry radar and shortages (P8-03). Not tied to the selected day.
class RadarSection extends ConsumerStatefulWidget {
  const RadarSection({super.key});

  @override
  ConsumerState<RadarSection> createState() => _RadarSectionState();
}

class _RadarSectionState extends ConsumerState<RadarSection> {
  List<ExpiringBatch>? _expiring;
  List<ExpiredBatch> _expired = const [];
  List<ShortageItem> _short = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final e = await ref.read(reportRepositoryProvider).expiring();
    final x = await ref.read(expiryWriteoffRepositoryProvider).expired();
    final s = await ref.read(shortageRepositoryProvider).shortages();
    if (!mounted) return;
    setState(() {
      _expiring = e;
      _expired = x;
      _short = s;
    });
  }

  @override
  Widget build(BuildContext context) {
    final e = _expiring;
    if (e == null) return const SizedBox.shrink();
    int count(ExpiryBucket b) => e.where((x) => x.bucket == b).length;
    int value(ExpiryBucket b) => e.where((x) => x.bucket == b).fold(0, (a, x) => a + x.cost);
    final expiredValue = _expired.fold(0, (a, x) => a + x.cost);
    Widget bucket(String k, String title, ExpiryBucket b) => SizedBox(
          width: 230,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title),
                  Text('${count(b)} تشغيلة', key: Key('radar_${k}_n'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  Text('بقيمة ${formatAmount(value(b))}', key: Key('radar_${k}_v')),
                ],
              ),
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('رادار الصلاحية', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 230,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('منتهية وما زالت بالمخزون'),
                      Text('${_expired.length} تشغيلة', key: const Key('radar_expired_n'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      Text('بقيمة ${formatAmount(expiredValue)}', key: const Key('radar_expired_v')),
                    ],
                  ),
                ),
              ),
            ),
            bucket('30', 'خلال 30 يوماً', ExpiryBucket.within30),
            bucket('60', '31 – 60 يوماً', ExpiryBucket.within60),
            bucket('90', '61 – 90 يوماً', ExpiryBucket.within90),
          ],
        ),
        const SizedBox(height: 8),
        for (final x in e.take(12))
          ListTile(
            dense: true,
            title: Text(x.productName),
            subtitle: Text('تشغيلة ${x.batchNumber} · تنتهي ${_date(x.expiry)} · كمية ${x.qty}'),
            trailing: Text('${x.daysLeft} يوم'),
          ),
        const SizedBox(height: 16),
        Text('النواقص (${_short.length})', key: const Key('short_title'), style: Theme.of(context).textTheme.titleMedium),
        for (final s in _short.take(10))
          ListTile(
            dense: true,
            title: Text(s.name),
            subtitle: Text('المخزون ${s.stock} · حد الطلب ${s.minStock} · مباع 30 يوماً ${s.sold30}'),
            trailing: Text('اقتراح: ${s.suggested}'),
          ),
      ],
    );
  }
}

/// Closed shifts of the selected day with shortages/surpluses (P8-04).
class ShiftAuditSection extends ConsumerStatefulWidget {
  const ShiftAuditSection({super.key, required this.day});

  final DateTime day;

  @override
  ConsumerState<ShiftAuditSection> createState() => _ShiftAuditSectionState();
}

class _ShiftAuditSectionState extends ConsumerState<ShiftAuditSection> {
  List<ShiftAudit>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ShiftAuditSection old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day) _load();
  }

  Future<void> _load() async {
    final r = await ref.read(reportRepositoryProvider).shifts(widget.day, widget.day);
    if (mounted) setState(() => _rows = r);
  }

  static String _hm(DateTime? d) => d == null
      ? '-'
      : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const SizedBox.shrink();
    final shortage = rows.where((r) => r.difference < 0).fold(0, (a, r) => a - r.difference);
    final surplus = rows.where((r) => r.difference > 0).fold(0, (a, r) => a + r.difference);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('الورديات المغلقة (${rows.length})', key: const Key('shifts_title'), style: Theme.of(context).textTheme.titleMedium),
        if (rows.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'إجمالي العجز: ${formatAmount(shortage)} · إجمالي الزيادة: ${formatAmount(surplus)}',
              key: const Key('shifts_totals'),
            ),
          ),
        if (rows.isEmpty) const Text('لا توجد ورديات مغلقة في هذا اليوم'),
        for (final r in rows)
          ListTile(
            key: Key('shift_${r.id}'),
            dense: true,
            title: Text('${r.cashier} · ${_hm(r.openedAt)} – ${_hm(r.closedAt)}'),
            subtitle: Text('المتوقع ${formatAmount(r.expected)} · المعدود ${formatAmount(r.counted)}'),
            trailing: Text(
              r.difference == 0
                  ? 'مطابقة'
                  : r.difference < 0
                      ? 'عجز ${formatAmount(-r.difference)}'
                      : 'زيادة ${formatAmount(r.difference)}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: r.difference < 0
                    ? const Color(0xFFB91C1C)
                    : r.difference > 0
                        ? const Color(0xFFC2410C)
                        : const Color(0xFF0F766E),
              ),
            ),
          ),
      ],
    );
  }
}

/// Debts and stock value (P8-05). Not tied to the selected day.
class BalancesSection extends ConsumerStatefulWidget {
  const BalancesSection({super.key});

  @override
  ConsumerState<BalancesSection> createState() => _BalancesSectionState();
}

class _BalancesSectionState extends ConsumerState<BalancesSection> {
  Balances? _b;

  @override
  void initState() {
    super.initState();
    ref.read(reportRepositoryProvider).balances().then((b) {
      if (mounted) setState(() => _b = b);
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = _b;
    if (b == null) return const SizedBox.shrink();
    Widget box(String k, String title, int v) => SizedBox(
          width: 230,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title),
                  const SizedBox(height: 6),
                  Text(formatAmount(v), key: Key('bal_$k'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
        );
    Widget list(String title, List<PartyBalance> rows, String k) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              if (rows.isEmpty) const Text('لا يوجد'),
              for (final r in rows)
                Text('${r.name}: ${formatAmount(r.amount)}', key: Key('bal_${k}_${r.name}')),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('الديون وقيمة المخزون', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            box('customers', 'ديون العملاء (لنا)', b.customerDebt),
            box('suppliers', 'مستحقات الموردين (علينا)', b.supplierDebt),
            box('stock', 'قيمة المخزون بالتكلفة', b.stockValue),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            list('أكبر المدينين', b.topDebtors, 'debtor'),
            const SizedBox(width: 16),
            list('أكبر مستحقات الموردين', b.topSuppliers, 'supplier'),
          ],
        ),
      ],
    );
  }
}

/// Profit over a period, best sellers and dead stock (P8-06).
class PeriodSection extends ConsumerStatefulWidget {
  const PeriodSection({super.key});

  @override
  ConsumerState<PeriodSection> createState() => _PeriodSectionState();
}

class _PeriodSectionState extends ConsumerState<PeriodSection> {
  int _days = 7;
  DaySummary? _sum;
  List<ProductSales> _top = const [];
  List<DeadProduct> _dead = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(reportRepositoryProvider);
    final n = DateTime.now();
    final last = DateTime(n.year, n.month, n.day);
    final first = DateTime(n.year, n.month, n.day - (_days - 1));
    final s = await repo.range(first, last);
    final t = await repo.topProducts(first, last);
    final d = await repo.deadStock(days: _days < 30 ? 60 : 90);
    if (!mounted) return;
    setState(() {
      _sum = s;
      _top = t;
      _dead = d;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _sum;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('أداء الفترة', style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            SegmentedButton<int>(
              key: const Key('period_seg'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 1, label: Text('اليوم')),
                ButtonSegment(value: 7, label: Text('7 أيام')),
                ButtonSegment(value: 30, label: Text('30 يوماً')),
              ],
              selected: {_days},
              onSelectionChanged: (v) {
                setState(() => _days = v.first);
                _load();
              },
            ),
          ],
        ),
        if (s != null) ...[
          const SizedBox(height: 8),
          Text(
            'مبيعات ${formatAmount(s.profit.netSales)} · ربح إجمالي ${formatAmount(s.profit.grossProfit)} · '
            'صافي الربح ${formatAmount(s.profit.netProfit)} · ${s.invoiceCount} فاتورة',
            key: const Key('period_summary'),
          ),
        ],
        const SizedBox(height: 12),
        const Text('الأكثر مبيعاً (بالإيراد)', style: TextStyle(fontWeight: FontWeight.bold)),
        if (_top.isEmpty) const Text('لا مبيعات في هذه الفترة'),
        for (final p in _top)
          ListTile(
            dense: true,
            title: Text(p.name),
            subtitle: Text('كمية ${p.qtyBase}'),
            trailing: Text(formatAmount(p.revenue)),
          ),
        const SizedBox(height: 12),
        Text('راكد (لم يُبَع منذ ${_days < 30 ? 60 : 90} يوماً وله مخزون)', style: const TextStyle(fontWeight: FontWeight.bold)),
        if (_dead.isEmpty) const Text('لا يوجد'),
        for (final p in _dead)
          ListTile(
            dense: true,
            title: Text(p.name),
            subtitle: Text(p.lastSold == null ? 'لم يُبَع أبداً · كمية ${p.qty}' : 'آخر بيع ${_date(p.lastSold!)} · كمية ${p.qty}'),
            trailing: Text(formatAmount(p.cost)),
          ),
      ],
    );
  }
}
