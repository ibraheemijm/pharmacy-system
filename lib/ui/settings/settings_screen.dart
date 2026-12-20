import 'dart:io';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:path/path.dart' as pth;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/settings_repository.dart';
import '../../services/backup_service.dart';
import '../../app_version.dart';
import '../../services/db_key_store.dart';
import '../../services/update_service.dart';
import 'restore_dialog.dart';
import 'sync_section.dart';
import '../shift/shift_actions.dart' show showSnack;

/// Pharmacy name and receipt options (P4-09).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _footer = TextEditingController();
  String _paper = '80';
  bool _auto = false;
  bool _loaded = false;
  String _backupInfo = '';
  bool _backingUp = false;
  final _updateUrl = TextEditingController();
  String _updateStatus = '';
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await ref.read(settingsRepositoryProvider).all();
    if (!mounted) return;
    setState(() {
      _updateUrl.text = s[SettingKeys.updateUrl] ?? '';
      _name.text = s[SettingKeys.pharmacyName] ?? '';
      _phone.text = s[SettingKeys.phone] ?? '';
      _footer.text = s[SettingKeys.receiptFooter] ?? '';
      _paper = s[SettingKeys.receiptPaper] == '58' ? '58' : '80';
      _auto = s[SettingKeys.autoPrint] == '1';
      _loaded = true;
    });
    await _refreshBackupInfo();
  }

  Future<void> _refreshBackupInfo() async {
    final svc = ref.read(backupServiceProvider);
    final last = await svc.lastBackupAt();
    final err = await ref
        .read(settingsRepositoryProvider)
        .get(SettingKeys.lastBackupError);
    if (!mounted) return;
    setState(() {
      _backupInfo = [
        last == null ? 'لم تُؤخذ نسخة بعد' : 'آخر نسخة: ${_fmt(last)}',
        if (err != null && err.isNotEmpty) 'فشلت آخر محاولة: $err',
      ].join('\n');
    });
  }

  static String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _checkUpdate() async {
    setState(() {
      _updating = true;
      _updateStatus = 'جارٍ التحقق...';
    });
    final settings = ref.read(settingsRepositoryProvider);
    try {
      final url = _updateUrl.text.trim();
      await settings.set(SettingKeys.updateUrl, url);
      final info = await ref.read(updateServiceProvider).check(url, appVersion);
      if (!mounted) return;
      if (info == null) {
        setState(() => _updateStatus = 'أنت على أحدث إصدار ($appVersion)');
        return;
      }
      setState(() => _updateStatus = 'يتوفر إصدار ${info.version}');
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('تحديث إلى ${info.version}'),
          content: Text(
            '${info.notes.isEmpty ? '' : '${info.notes}\n\n'}'
            'سيُنزَّل المثبّت ويُتحقَّق من سلامته ثم يُغلق التطبيق ويبدأ التثبيت. '
            'أغلق الوردية المفتوحة وخذ نسخة احتياطية أولاً.',
            key: const Key('update_dialog_text'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('لاحقاً'),
            ),
            FilledButton(
              key: const Key('update_install'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تنزيل وتثبيت'),
            ),
          ],
        ),
      );
      if (go != true || !mounted) return;
      final tmp = await getTemporaryDirectory();
      final file = await ref.read(updateServiceProvider).download(
            info,
            Directory(pth.join(tmp.path, 'pharmacy_update')),
            onProgress: (r, t) {
              if (mounted) {
                setState(() => _updateStatus =
                    t == null ? 'تنزيل ${r ~/ 1024} ك.ب' : 'تنزيل ${(r * 100 ~/ t)}%');
              }
            },
          );
      if (!mounted) return;
      setState(() => _updateStatus = 'تم التحقق من الملف، جارٍ بدء التثبيت...');
      await ref.read(installerLauncherProvider)(file);
    } on UpdateException catch (e) {
      if (mounted) setState(() => _updateStatus = '$e');
    } on Object catch (e) {
      if (mounted) setState(() => _updateStatus = 'خطأ: $e');
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _showRecoveryKey() async {
    String? key;
    try {
      key = await DbKeyStore().read();
    } on Object {
      key = null;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مفتاح استعادة التشفير'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'قاعدة البيانات والنسخ الاحتياطية مشفّرة بهذا المفتاح. بدونه لا يمكن '
                'استعادة أي نسخة على جهاز آخر أو بعد إعادة تثبيت ويندوز. '
                'احفظه في مكان آمن خارج هذا الجهاز ولا تشاركه مع أحد.',
              ),
              const SizedBox(height: 12),
              SelectableText(
                key ?? 'تعذّر قراءة المفتاح من هذا الجهاز',
                key: const Key('recovery_key'),
                textDirection: TextDirection.ltr,
              ),
            ],
          ),
        ),
        actions: [
          if (key != null)
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: key!)),
              child: const Text('نسخ'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Future<void> _backupNow() async {
    setState(() => _backingUp = true);
    try {
      final BackupResult r = await ref.read(backupServiceProvider).backupNow();
      if (mounted) showSnack(context, 'تم النسخ إلى ${r.path}');
    } on Object catch (e) {
      if (mounted) showSnack(context, 'فشل النسخ: $e');
    }
    await _refreshBackupInfo();
    if (mounted) setState(() => _backingUp = false);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _footer.dispose();
    _updateUrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final repo = ref.read(settingsRepositoryProvider);
    await repo.set(SettingKeys.pharmacyName, _name.text.trim());
    await repo.set(SettingKeys.phone, _phone.text.trim());
    await repo.set(SettingKeys.receiptFooter, _footer.text.trim());
    await repo.set(SettingKeys.receiptPaper, _paper);
    await repo.set(SettingKeys.autoPrint, _auto ? '1' : '0');
    if (mounted) showSnack(context, 'تم حفظ الإعدادات');
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Center(child: Text('جارٍ التحميل...'));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('الإعدادات', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              key: const Key('set_name'),
              controller: _name,
              decoration: const InputDecoration(labelText: 'اسم الصيدلية (يُطبع على الفاتورة)'),
            ),
            TextField(
              key: const Key('set_phone'),
              controller: _phone,
              decoration: const InputDecoration(labelText: 'الهاتف'),
            ),
            TextField(
              key: const Key('set_footer'),
              controller: _footer,
              decoration: const InputDecoration(labelText: 'عبارة أسفل الفاتورة'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const Key('set_paper'),
              initialValue: _paper,
              decoration: const InputDecoration(labelText: 'عرض ورق الطابعة'),
              items: const [
                DropdownMenuItem(value: '80', child: Text('80 ملم')),
                DropdownMenuItem(value: '58', child: Text('58 ملم')),
              ],
              onChanged: (v) => setState(() => _paper = v ?? '80'),
            ),
            SwitchListTile(
              key: const Key('set_auto_print'),
              contentPadding: EdgeInsets.zero,
              title: const Text('طباعة الفاتورة تلقائياً بعد كل بيع'),
              value: _auto,
              onChanged: (v) => setState(() => _auto = v),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton(
                key: const Key('set_save'),
                onPressed: _save,
                child: const Text('حفظ'),
              ),
            ),
            const Divider(height: 32),
            Text('النسخ الاحتياطي', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text(
              'تؤخذ نسخة تلقائية مرة كل يوم وتُحفظ آخر 14 نسخة (مشفّرة) في مجلد '
              'Documents/PharmacyBackups. انسخ هذا المجلد دورياً إلى قرص خارجي، '
              'واحفظ مفتاح الاستعادة بشكل منفصل.',
            ),
            const SizedBox(height: 8),
            Text(_backupInfo, key: const Key('backup_info')),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                key: const Key('backup_now'),
                onPressed: _backingUp ? null : _backupNow,
                child: const Text('نسخ احتياطي الآن'),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                key: const Key('restore_open'),
                onPressed: () => showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const RestoreDialog(),
                ),
                child: const Text('استعادة نسخة احتياطية'),
              ),
            ),
            const Divider(height: 32),
            const SyncSection(),
            const Divider(height: 32),
            Text('تحديث التطبيق', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('الإصدار الحالي: $appVersion', key: const Key('app_version_text')),
            const SizedBox(height: 8),
            TextField(
              key: const Key('update_url'),
              controller: _updateUrl,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'رابط ملف التحديث (https)',
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton(
                  key: const Key('update_check'),
                  onPressed: _updating ? null : _checkUpdate,
                  child: const Text('التحقق من تحديث'),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(_updateStatus, key: const Key('update_status'))),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                key: const Key('show_recovery_key'),
                onPressed: _showRecoveryKey,
                child: const Text('عرض مفتاح استعادة التشفير'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
