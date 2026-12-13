import 'package:drift/drift.dart';

import '../db/app_database.dart';

/// Appends one row to the append-only audit log (D-005).
Future<void> writeAudit(
  AppDatabase db, {
  required String action,
  required DateTime at,
  String? userId,
  String? entityType,
  String? entityId,
  String? detailsJson,
}) {
  return db.into(db.auditLog).insert(
        AuditLogCompanion.insert(
          action: action,
          userId: Value(userId),
          entityType: Value(entityType),
          entityId: Value(entityId),
          detailsJson: Value(detailsJson),
          createdAt: Value(at.toUtc()),
        ),
      );
}
