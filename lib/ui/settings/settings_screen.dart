import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/settings_repository.dart';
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await ref.read(settingsRepositoryProvider).all();
    if (!mounted) return;
    setState(() {
      _name.text = s[SettingKeys.pharmacyName] ?? '';
      _phone.text = s[SettingKeys.phone] ?? '';
      _footer.text = s[SettingKeys.receiptFooter] ?? '';
      _paper = s[SettingKeys.receiptPaper] == '58' ? '58' : '80';
      _auto = s[SettingKeys.autoPrint] == '1';
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _footer.dispose();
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
          ],
        ),
      ),
    );
  }
}
