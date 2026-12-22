import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'auth/session.dart';
import 'db/app_database.dart';
import '../domain/clock_guard.dart';
import '../services/backup_service.dart';
import '../services/db_key_store.dart';
import '../services/sync_service.dart';
import '../services/update_service.dart';
import 'repositories/auth_repository.dart';
import 'repositories/customer_repository.dart';
import 'repositories/clock_guard_repository.dart';
import 'repositories/expense_repository.dart';
import 'repositories/expiry_writeoff_repository.dart';
import 'repositories/product_import_repository.dart';
import 'repositories/product_repository.dart';
import 'repositories/sale_repository.dart';
import 'repositories/purchase_repository.dart';
import 'repositories/settings_repository.dart';
import 'repositories/shift_repository.dart';
import 'repositories/report_repository.dart';
import 'repositories/shortage_repository.dart';
import 'repositories/stock_count_repository.dart';
import 'repositories/supplier_repository.dart';

/// The single local database. Tests override it with an in-memory one.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.open();
  ref.onDispose(db.close);
  return db;
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(databaseProvider)),
);

final shiftRepositoryProvider = Provider<ShiftRepository>(
  (ref) => ShiftRepository(ref.watch(databaseProvider)),
);

final expenseRepositoryProvider = Provider<ExpenseRepository>(
  (ref) => ExpenseRepository(ref.watch(databaseProvider)),
);

final productRepositoryProvider = Provider<ProductRepository>(
  (ref) => ProductRepository(ref.watch(databaseProvider)),
);

final purchaseRepositoryProvider = Provider<PurchaseRepository>(
  (ref) => PurchaseRepository(ref.watch(databaseProvider)),
);

/// True on first run (no users yet): show the owner setup screen.
final needsSetupProvider = FutureProvider<bool>(
  (ref) => ref.watch(authRepositoryProvider).needsSetup(),
);

class SessionNotifier extends Notifier<Session?> {
  @override
  Session? build() => null;

  void signIn(Session session) => state = session;

  void signOut() => state = null;
}

final sessionProvider =
    NotifierProvider<SessionNotifier, Session?>(SessionNotifier.new);

/// The signed-in user's open shift (null when none). Invalidate after
/// opening or closing a shift.
final currentShiftProvider = FutureProvider<Shift?>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null) return null;
  return ref.watch(shiftRepositoryProvider).currentShift(session.user.id);
});

final shiftFiguresProvider = FutureProvider.family<ShiftFigures, String>(
  (ref, shiftId) => ref.watch(shiftRepositoryProvider).figures(shiftId),
);

final shiftExpensesProvider = FutureProvider.family<List<Expense>, String>(
  (ref, shiftId) => ref.watch(expenseRepositoryProvider).forShift(shiftId),
);

final saleRepositoryProvider = Provider<SaleRepository>(
  (ref) => SaleRepository(ref.watch(databaseProvider)),
);

final customerRepositoryProvider = Provider<CustomerRepository>(
  (ref) => CustomerRepository(ref.watch(databaseProvider)),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(databaseProvider)),
);

final supplierRepositoryProvider = Provider<SupplierRepository>(
  (ref) => SupplierRepository(ref.watch(databaseProvider)),
);

final stockCountRepositoryProvider = Provider<StockCountRepository>(
  (ref) => StockCountRepository(ref.watch(databaseProvider)),
);

final expiryWriteoffRepositoryProvider = Provider<ExpiryWriteoffRepository>(
  (ref) => ExpiryWriteoffRepository(ref.watch(databaseProvider)),
);

final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => ReportRepository(ref.watch(databaseProvider)),
);

final shortageRepositoryProvider = Provider<ShortageRepository>(
  (ref) => ShortageRepository(ref.watch(databaseProvider)),
);

final productImportRepositoryProvider = Provider<ProductImportRepository>(
  (ref) => ProductImportRepository(
    ref.watch(databaseProvider),
    ref.watch(productRepositoryProvider),
  ),
);

/// Local backups; folder = setting `backup_dir` or `<Documents>/PharmacyBackups`.
final backupServiceProvider = Provider<BackupService>((ref) {
  final settings = ref.watch(settingsRepositoryProvider);
  return BackupService(
    ref.watch(databaseProvider),
    settings,
    () async {
      final custom = (await settings.get(SettingKeys.backupDir))?.trim();
      if (custom != null && custom.isNotEmpty) return Directory(custom);
      final docs = await getApplicationDocumentsDirectory();
      return Directory(p.join(docs.path, 'PharmacyBackups'));
    },
    keyProvider: () => DbKeyStore().read(),
  );
});

final clockGuardRepositoryProvider = Provider<ClockGuardRepository>(
  (ref) => ClockGuardRepository(
    ref.watch(databaseProvider),
    ref.watch(settingsRepositoryProvider),
  ),
);

/// Current clock verdict; invalidated by the periodic check in main().
final clockStatusProvider = FutureProvider.autoDispose<ClockCheck>(
  (ref) => ref.watch(clockGuardRepositoryProvider).check(),
);

final updateServiceProvider = Provider<UpdateService>((ref) => UpdateService());

/// Runs the downloaded installer. Overridden in tests.
final installerLauncherProvider =
    Provider<Future<void> Function(File)>((ref) => launchInstaller);

/// Cloud sync (P7). Credentials in the secure store; transport overridable in tests.
final syncConfigStoreProvider = Provider<SyncConfigStore>((ref) => SyncConfigStore());

final syncTransportFactoryProvider = Provider<SyncTransport Function(SyncConfig)>(
  (ref) => SupabaseTransport.new,
);

final syncRunnerProvider = Provider<SyncRunner>((ref) {
  final runner = SyncRunner(
    db: () => ref.read(databaseProvider),
    store: ref.watch(syncConfigStoreProvider),
    transportFor: ref.watch(syncTransportFactoryProvider),
  );
  ref.onDispose(runner.stop);
  return runner;
});
