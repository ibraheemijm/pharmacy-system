import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../data/app_providers.dart';
import '../../data/db/app_database.dart';
import '../../services/db_key_store.dart';
import '../../services/restore_service.dart';

/// Lets the owner pick a backup file; overridden in tests.
final backupPickerProvider = Provider<Future<File?> Function()>((ref) => () async {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.any,
        dialogTitle: 'اختر ملف النسخة الاحتياطية',
      );
      final path = res?.files.single.path;
      return path == null ? null : File(path);
    });

/// Live database file; overridden in tests.
final liveDatabaseFileProvider =
    Provider<Future<File> Function()>((ref) => databaseFile);

/// Restore a backup (P6-05). Owns its controller (D-032).
class RestoreDialog extends ConsumerStatefulWidget {
  const RestoreDialog({super.key});

  @override
  ConsumerState<RestoreDialog> createState() => _RestoreDialogState();
}

class _RestoreDialogState extends ConsumerState<RestoreDialog> {
  final _key = TextEditingController();
  File? _file;
  RestoreCheck? _check;
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<String?> _liveKey() => DbKeyStore().read();

  Future<void> _pick() async {
    final f = await ref.read(backupPickerProvider)();
    if (f == null) return;
    setState(() {
      _file = f;
      _error = null;
    });
    await _validate();
  }

  Future<void> _validate() async {
    final f = _file;
    if (f == null) return;
    final typed = _key.text.trim().toLowerCase();
    // Same-device backups open with this device's key; others need the typed key.
    final candidates = [if (typed.isNotEmpty) typed, await _liveKey()];
    RestoreCheck? last;
    for (final k in candidates) {
      last = inspectBackup(f, key: k, maxSchema: AppDatabase.currentSchemaVersion);
      if (last.ok) break;
    }
    last ??= inspectBackup(f, maxSchema: AppDatabase.currentSchemaVersion);
    if (mounted) setState(() => _check = last);
  }

  Future<void> _restore() async {
    final f = _file;
    if (f == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final liveKey = await _liveKey();
      if (liveKey == null) throw RestoreException('مفتاح هذا الجهاز غير موجود');
      final typed = _key.text.trim().toLowerCase();
      // Pick the key that actually opens the backup.
      String? backupKey;
      for (final k in [if (typed.isNotEmpty) typed, liveKey]) {
        if (inspectBackup(f, key: k, maxSchema: AppDatabase.currentSchemaVersion).ok) {
          backupKey = k;
          break;
        }
      }
      final live = await ref.read(liveDatabaseFileProvider)();
      await ref.read(databaseProvider).close();
      await restoreDatabaseFile(
        backup: f,
        backupKey: backupKey,
        live: live,
        liveKey: liveKey,
        safetyDir: Directory(p.join(live.parent.path, 'PharmacyBackups')),
        maxSchema: AppDatabase.currentSchemaVersion,
      );
      if (mounted) setState(() => _done = true);
    } on RestoreException catch (e) {
      if (mounted) setState(() => _error = '$e');
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'خطأ: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return AlertDialog(
        title: const Text('تمت الاستعادة'),
        content: const Text(
          'أغلق التطبيق ثم افتحه من جديد لتحميل النسخة المستعادة. '
          'حُفظت قاعدتك السابقة في مجلد PharmacyBackups باسم pre-restore.',
          key: Key('restore_done'),
        ),
        actions: [
          FilledButton(
            key: const Key('restore_exit'),
            onPressed: () => SystemNavigator.pop(),
            child: const Text('إغلاق التطبيق'),
          ),
        ],
      );
    }
    final check = _check;
    return AlertDialog(
      title: const Text('استعادة نسخة احتياطية'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'تحذير: ستُستبدل كل بيانات البرنامج الحالية بمحتوى النسخة. '
              'تُحفظ قاعدتك الحالية قبل ذلك احتياطاً.',
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const Key('restore_pick'),
              onPressed: _busy ? null : _pick,
              child: Text(_file == null ? 'اختيار ملف النسخة' : p.basename(_file!.path)),
            ),
            TextField(
              key: const Key('restore_key'),
              controller: _key,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'مفتاح الاستعادة (لنسخة من جهاز آخر فقط)',
              ),
              onChanged: (_) => _validate(),
            ),
            if (check != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  check.ok ? 'النسخة سليمة وجاهزة للاستعادة' : check.error!,
                  key: const Key('restore_check'),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, key: const Key('restore_error')),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('restore_run'),
          onPressed: _busy || !(check?.ok ?? false) ? null : _restore,
          child: const Text('استعادة'),
        ),
      ],
    );
  }
}
