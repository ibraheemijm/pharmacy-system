import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/db/encryption.dart';
import '../../services/db_key_store.dart';

/// Shown at start-up when the database is encrypted but this device has no key
/// (e.g. after reinstalling Windows). The owner types the recovery key.
class KeyRecoveryScreen extends StatefulWidget {
  const KeyRecoveryScreen({
    super.key,
    required this.databaseFile,
    required this.onRecovered,
    this.store,
  });

  final File databaseFile;
  final VoidCallback onRecovered;
  final DbKeyStore? store;

  @override
  State<KeyRecoveryScreen> createState() => _KeyRecoveryScreenState();
}

class _KeyRecoveryScreenState extends State<KeyRecoveryScreen> {
  final _key = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final key = _key.text.trim().toLowerCase();
    if (!isValidDbKey(key)) {
      setState(() => _error = 'المفتاح يجب أن يكون 64 حرفاً من 0-9 و a-f');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      verifyDbKey(widget.databaseFile, key);
    } on Object {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'هذا المفتاح لا يفتح قاعدة البيانات';
        });
      }
      return;
    }
    await (widget.store ?? DbKeyStore()).write(key);
    widget.onRecovered();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'مفتاح التشفير غير موجود على هذا الجهاز',
                style: TextStyle(fontSize: 20),
              ),
              const SizedBox(height: 8),
              const Text(
                'قاعدة البيانات مشفّرة. أدخل «مفتاح استعادة التشفير» الذي حفظته '
                'من شاشة الإعدادات في الجهاز السابق.',
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('recovery_input'),
                controller: _key,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'مفتاح الاستعادة'),
                onSubmitted: (_) => _submit(),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, key: const Key('recovery_error')),
                ),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('recovery_submit'),
                onPressed: _busy ? null : _submit,
                child: const Text('فتح'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
