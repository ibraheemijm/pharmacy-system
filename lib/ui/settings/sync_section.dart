import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../services/sync_service.dart';

/// Settings block for cloud sync (P7-02/P7-04): connection + status.
class SyncSection extends ConsumerStatefulWidget {
  const SyncSection({super.key});

  @override
  ConsumerState<SyncSection> createState() => _SyncSectionState();
}

class _SyncSectionState extends ConsumerState<SyncSection> {
  final _url = TextEditingController();
  final _anon = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  String _status = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _url.dispose();
    _anon.dispose();
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cfg = await ref.read(syncConfigStoreProvider).read();
    if (cfg != null && mounted) {
      _url.text = cfg.url;
      _anon.text = cfg.anonKey;
      _email.text = cfg.email;
      _pass.text = cfg.password;
    }
    await _refresh();
  }

  Future<void> _refresh() async {
    final cfg = await ref.read(syncConfigStoreProvider).read();
    if (!mounted) return;
    if (cfg == null) {
      setState(() => _status = 'المزامنة غير مفعّلة');
      return;
    }
    final runner = ref.read(syncRunnerProvider);
    final pending = await SyncService(ref.read(databaseProvider), runner.transportFor?.call(cfg) ?? SupabaseTransport(cfg)).pendingCount();
    if (!mounted) return;
    setState(() {
      _status = [
        'بانتظار الرفع: $pending',
        if (runner.lastOk != null) 'آخر نجاح: ${runner.lastOk!.hour.toString().padLeft(2, '0')}:${runner.lastOk!.minute.toString().padLeft(2, '0')}',
        if (runner.lastError != null) 'آخر خطأ: ${runner.lastError}',
      ].join('\n');
    });
  }

  Future<void> _saveAndTest() async {
    final cfg = SyncConfig(
      url: _url.text.trim(),
      anonKey: _anon.text.trim(),
      email: _email.text.trim(),
      password: _pass.text,
    );
    if (cfg.url.isEmpty || cfg.anonKey.isEmpty || cfg.email.isEmpty || cfg.password.isEmpty) {
      setState(() => _status = 'أكمل كل الحقول');
      return;
    }
    setState(() {
      _busy = true;
      _status = 'جارٍ الاختبار...';
    });
    try {
      await ref.read(syncTransportFactoryProvider)(cfg).check();
      final wasOff = await ref.read(syncConfigStoreProvider).read() == null;
      await ref.read(syncConfigStoreProvider).write(cfg);
      if (wasOff) await ref.read(databaseProvider).requeueAllForSync();
      final r = await ref.read(syncRunnerProvider).runNow();
      if (!mounted) return;
      setState(() => _status = r != null && !r.ok
          ? 'حُفظ الاتصال لكن فشل الرفع: ${r.error}'
          : 'تم الاتصال وحُفظت الإعدادات');
    } on Object catch (e) {
      if (mounted) setState(() => _status = 'فشل: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _syncNow() async {
    setState(() => _busy = true);
    await ref.read(syncRunnerProvider).runNow();
    await _refresh();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _disable() async {
    await ref.read(syncConfigStoreProvider).clear();
    _pass.clear();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    Widget field(String key, String label, TextEditingController c, {bool secret = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            key: Key(key),
            controller: c,
            obscureText: secret,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: label, isDense: true),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('المزامنة السحابية (Supabase)', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        field('sync_url', 'Project URL (https://xxxx.supabase.co)', _url),
        field('sync_anon', 'anon / publishable key', _anon),
        field('sync_email', 'بريد حساب الجهاز', _email),
        field('sync_pass', 'كلمة سر حساب الجهاز', _pass, secret: true),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              key: const Key('sync_save'),
              onPressed: _busy ? null : _saveAndTest,
              child: const Text('اختبار وحفظ'),
            ),
            OutlinedButton(
              key: const Key('sync_now'),
              onPressed: _busy ? null : _syncNow,
              child: const Text('مزامنة الآن'),
            ),
            TextButton(
              key: const Key('sync_off'),
              onPressed: _busy ? null : _disable,
              child: const Text('إيقاف المزامنة'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(_status, key: const Key('sync_status')),
      ],
    );
  }
}
