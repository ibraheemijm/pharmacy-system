import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/product_import_repository.dart';
import '../../services/product_csv.dart';
import '../pos/pos_providers.dart';
import 'products_providers.dart';

/// Bulk product import from CSV text (P5-07): pick a file or paste, preview,
/// import. Owns its controller (D-032).
class ImportProductsDialog extends ConsumerStatefulWidget {
  const ImportProductsDialog({super.key});

  @override
  ConsumerState<ImportProductsDialog> createState() =>
      _ImportProductsDialogState();
}

class _ImportProductsDialogState extends ConsumerState<ImportProductsDialog> {
  final _text = TextEditingController();
  ProductCsvResult? _parsed;
  ImportReport? _report;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv', 'txt'],
        withData: true,
      );
      final bytes = res?.files.single.bytes;
      if (bytes == null) return;
      setState(() {
        _text.text = utf8.decode(bytes, allowMalformed: true);
        _parsed = null;
        _report = null;
        _error = null;
      });
      _preview();
    } on Object catch (e) {
      setState(() => _error = 'تعذّر فتح الملف: $e');
    }
  }

  void _preview() {
    setState(() {
      _parsed = parseProductsCsv(_text.text);
      _report = null;
      _error = null;
    });
  }

  Future<void> _import() async {
    final rows = _parsed?.rows ?? const <ProductCsvRow>[];
    if (rows.isEmpty) return;
    setState(() => _busy = true);
    try {
      final report = await ref
          .read(productImportRepositoryProvider)
          .import(rows, userId: ref.read(sessionProvider)?.user.id);
      ref.invalidate(productsListProvider);
      ref.invalidate(posSearchProvider);
      if (mounted) setState(() => _report = report);
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final parsed = _parsed;
    final report = _report;
    return AlertDialog(
      title: const Text('استيراد أصناف من CSV'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'الأعمدة: الاسم (مطلوب)، الاسم التجاري، المادة الفعالة، الباركود، '
                'الحد الأدنى، الوحدات بصيغة حبة=1:50;شريط=10:450. '
                'في Excel احفظ الملف باسم «CSV UTF-8». الأصناف الموجودة لا تتغيّر.',
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  OutlinedButton(
                    key: const Key('imp_pick'),
                    onPressed: _busy ? null : _pick,
                    child: const Text('اختيار ملف'),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    key: const Key('imp_template'),
                    onPressed: () {
                      _text.text = csvTemplate;
                      _preview();
                    },
                    child: const Text('نموذج'),
                  ),
                ],
              ),
              TextField(
                key: const Key('imp_text'),
                controller: _text,
                minLines: 5,
                maxLines: 8,
                decoration: const InputDecoration(hintText: 'الصق محتوى CSV هنا'),
                onChanged: (_) => setState(() {
                  _parsed = null;
                  _report = null;
                }),
              ),
              if (_error != null)
                Text(_error!, key: const Key('imp_error')),
              if (parsed != null && report == null) ...[
                const SizedBox(height: 8),
                Text(
                  'صالح للاستيراد: ${parsed.rows.length} · أخطاء: ${parsed.errors.length}',
                  key: const Key('imp_preview'),
                ),
                for (final e in parsed.errors.take(8)) Text('• $e'),
              ],
              if (report != null) ...[
                const SizedBox(height: 8),
                Text(
                  'تم إنشاء ${report.created} · تخطّي ${report.skipped.length} · فشل ${report.failed.length}',
                  key: const Key('imp_report'),
                ),
                for (final e in [...report.skipped, ...report.failed].take(8))
                  Text('• $e'),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(report == null ? 'إلغاء' : 'إغلاق'),
        ),
        if (report == null) ...[
          OutlinedButton(
            key: const Key('imp_preview_btn'),
            onPressed: _busy || _text.text.trim().isEmpty ? null : _preview,
            child: const Text('معاينة'),
          ),
          FilledButton(
            key: const Key('imp_run'),
            onPressed: _busy || (parsed?.rows.isEmpty ?? true) ? null : _import,
            child: const Text('استيراد'),
          ),
        ],
      ],
    );
  }
}
