import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth/session.dart';
import 'db/app_database.dart';
import 'repositories/auth_repository.dart';

/// The single local database. Tests override it with an in-memory one.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.open();
  ref.onDispose(db.close);
  return db;
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(databaseProvider)),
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
