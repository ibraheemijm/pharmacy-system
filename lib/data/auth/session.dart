import '../db/app_database.dart';

/// The signed-in user and what they may do.
class Session {
  const Session({required this.user, required this.permissions});

  final User user;
  final Set<String> permissions;

  bool can(String permissionCode) => permissions.contains(permissionCode);
}
