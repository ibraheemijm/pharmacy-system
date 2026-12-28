import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'data/app_providers.dart';
import 'data/db/app_database.dart' show databaseFile;
import 'data/db/encryption.dart' show isPlainSqlite;
import 'services/db_key_store.dart';
import 'ui/auth/key_recovery_screen.dart';
import 'ui/auth/auth_gate.dart';
import 'ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Encrypted database but no key on this device: ask for the recovery key
  // before anything touches the database (P6-05).
  try {
    final file = await databaseFile();
    if (file.existsSync() && !isPlainSqlite(file) && await DbKeyStore().read() == null) {
      runApp(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: KeyRecoveryScreen(
          databaseFile: file,
          onRecovered: () => unawaited(_start()),
        ),
      ));
      return;
    }
  } on Object {
    // fall through: the normal start reports its own error
  }
  await _start();
}

Future<void> _start() async {
  final container = ProviderContainer();
  runApp(UncontrolledProviderScope(
    container: container,
    child: const PharmacyApp(),
  ));
  // Daily local backup (D-011): once at start, then re-checked every 6 hours
  // so a PC that stays on overnight still backs up each day.
  void tick() => unawaited(container.read(backupServiceProvider).backupIfDue());
  // Old (pre-encryption) backups are encrypted first, then today's backup runs.
  unawaited(container.read(backupServiceProvider).encryptLegacyBackups().whenComplete(tick));
  Timer.periodic(const Duration(hours: 6), (_) => tick());
  // Clock guard (D-042): advance the high-water mark every minute and refresh
  // the warning banner.
  Future<void> clockTick() async {
    try {
      await container.read(clockGuardRepositoryProvider).touch();
    } on Object {
      // the guard must never crash the app
    }
    container.invalidate(clockStatusProvider);
  }

  container.read(syncRunnerProvider).start();

  unawaited(clockTick());
  Timer.periodic(const Duration(minutes: 1), (_) => unawaited(clockTick()));
}

class PharmacyApp extends StatelessWidget {
  const PharmacyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'نظام الصيدلية',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // Arabic-first UI: force RTL for the whole app (D-012).
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const AuthGate(),
    );
  }
}
