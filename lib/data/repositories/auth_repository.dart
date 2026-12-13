import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/money.dart';
import '../../domain/permissions.dart';
import '../../domain/pin_hash.dart';
import '../auth/session.dart';
import '../db/app_database.dart';

/// Thrown when too many wrong PINs were entered for a username.
class LoginLockedException implements Exception {
  const LoginLockedException(this.retryAfter);

  final Duration retryAfter;

  @override
  String toString() => 'LoginLockedException(retryAfter: $retryAfter)';
}

class AuthRepository {
  AuthRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  static const maxFailedAttempts = 5;
  static const lockoutWindow = Duration(minutes: 5);

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// True until the first user (the owner) exists.
  Future<bool> needsSetup() async {
    final rows = await (_db.select(_db.users)..limit(1)).get();
    return rows.isEmpty;
  }

  /// Inserts the permission catalog and the default roles. Safe to call many
  /// times: existing rows are kept.
  Future<void> seedDefaults() async {
    await _db.transaction(() async {
      for (final p in allPermissions) {
        await _db.into(_db.permissions).insert(
              PermissionsCompanion.insert(
                code: p.code,
                description: Value(p.description),
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
      for (final entry in defaultRolePermissions.entries) {
        var role = await (_db.select(_db.roles)
              ..where((r) => r.name.equals(entry.key)))
            .getSingleOrNull();
        role ??= await _db.into(_db.roles).insertReturning(
              RolesCompanion.insert(
                name: entry.key,
                isSystem: const Value(true),
              ),
            );
        for (final code in entry.value) {
          await _db.into(_db.rolePermissions).insert(
                RolePermissionsCompanion.insert(
                  roleId: role.id,
                  permissionCode: code,
                ),
                mode: InsertMode.insertOrIgnore,
              );
        }
      }
    });
  }

  Future<User> createUser({
    required String username,
    required String displayName,
    required String pin,
    required String roleName,
    String? createdByUserId,
  }) async {
    pin = normalizeDigits(pin);
    if (!isValidPin(pin)) {
      throw ArgumentError.value(pin, 'pin', 'must be 4 to 8 digits');
    }
    final role = await (_db.select(_db.roles)
          ..where((r) => r.name.equals(roleName)))
        .getSingle();
    final salt = generateSalt();
    final user = await _db.into(_db.users).insertReturning(
          UsersCompanion.insert(
            username: _normalize(username),
            displayName: displayName.trim(),
            pinHash: hashPin(pin, salt),
            pinSalt: salt,
            roleId: role.id,
          ),
        );
    await _audit(
      'user.create',
      userId: createdByUserId,
      entityType: 'user',
      entityId: user.id,
    );
    return user;
  }

  /// Returns a [Session] on success, `null` for a wrong username/PIN, and
  /// throws [LoginLockedException] after too many recent failures.
  Future<Session?> login(String username, String pin) async {
    pin = normalizeDigits(pin);
    final name = _normalize(username);
    await _ensureNotLocked(name);

    final user = await (_db.select(_db.users)
          ..where((u) =>
              u.username.equals(name) &
              u.isActive.equals(true) &
              u.deletedAt.isNull()))
        .getSingleOrNull();

    // Always hash, so unknown usernames take as long as known ones.
    final ok = user != null
        ? verifyPin(pin, user.pinSalt, user.pinHash)
        : verifyPin(pin, 'unknown-user', hashPin('0000', 'unknown-user'));
    if (user == null || !ok) {
      await _audit('login.failed', details: jsonEncode({'username': name}));
      return null;
    }
    await _audit(
      'login.success',
      userId: user.id,
      details: jsonEncode({'username': name}),
    );
    return Session(
      user: user,
      permissions: await permissionsOfRole(user.roleId),
    );
  }

  Future<Set<String>> permissionsOfRole(String roleId) async {
    final rows = await (_db.select(_db.rolePermissions)
          ..where((rp) => rp.roleId.equals(roleId)))
        .get();
    return rows.map((r) => r.permissionCode).toSet();
  }

  String _normalize(String username) => username.trim().toLowerCase();

  Future<void> _ensureNotLocked(String name) async {
    final now = _clock();
    final cutoff = now.subtract(lockoutWindow);
    final details = jsonEncode({'username': name});
    final rows = await (_db.select(_db.auditLog)
          ..where((a) =>
              a.detailsJson.equals(details) &
              a.action.isIn(['login.failed', 'login.success']) &
              a.createdAt.isBiggerOrEqualValue(cutoff)))
        .get();

    DateTime? lastSuccess;
    for (final r in rows.where((r) => r.action == 'login.success')) {
      if (lastSuccess == null || r.createdAt.isAfter(lastSuccess)) {
        lastSuccess = r.createdAt;
      }
    }
    final failures = rows
        .where((r) =>
            r.action == 'login.failed' &&
            (lastSuccess == null || r.createdAt.isAfter(lastSuccess)))
        .toList();
    if (failures.length >= maxFailedAttempts) {
      final newest = failures
          .map((f) => f.createdAt)
          .reduce((a, b) => a.isAfter(b) ? a : b);
      final unlockAt = newest.add(lockoutWindow);
      throw LoginLockedException(unlockAt.difference(now));
    }
  }

  Future<void> _audit(
    String action, {
    String? userId,
    String? entityType,
    String? entityId,
    String? details,
  }) {
    return _db.into(_db.auditLog).insert(
          AuditLogCompanion.insert(
            action: action,
            userId: Value(userId),
            entityType: Value(entityType),
            entityId: Value(entityId),
            detailsJson: Value(details),
            createdAt: Value(_clock().toUtc()),
          ),
        );
  }
}
