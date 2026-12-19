import 'dart:convert';

import '../../domain/clock_guard.dart';
import '../db/app_database.dart';
import 'audit.dart';
import 'settings_repository.dart';

/// Persists the clock high-water mark and applies [checkClock] (P6-03).
class ClockGuardRepository {
  ClockGuardRepository(this._db, this._settings, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  static const _markKey = 'clock_last_seen';
  static const _alertKey = 'clock_alert_for';

  final AppDatabase _db;
  final SettingsRepository _settings;
  final DateTime Function() _clock;

  Future<DateTime?> _mark() async {
    final v = await _settings.get(_markKey);
    return v == null ? null : DateTime.tryParse(v);
  }

  Future<ClockCheck> check() async =>
      checkClock(now: _clock(), lastSeen: await _mark());

  /// Moves the mark forward while the clock is sane; never backwards. When the
  /// clock is suspicious it logs the event once per mark and keeps the mark.
  Future<ClockCheck> touch() async {
    final c = await check();
    if (!c.suspicious) {
      await _settings.set(_markKey, c.now.toIso8601String());
      return c;
    }
    final markText = c.lastSeen!.toIso8601String();
    if (await _settings.get(_alertKey) != markText) {
      await writeAudit(
        _db,
        action: 'clock.suspicious',
        at: c.now.toUtc(),
        detailsJson: jsonEncode({
          'last_seen': markText,
          'now': c.now.toIso8601String(),
          'behind_minutes': c.behind.inMinutes,
        }),
      );
      await _settings.set(_alertKey, markText);
    }
    return c;
  }

  /// The owner confirms the current clock is right: the mark is reset to now.
  Future<void> acknowledge({String? userId}) async {
    final c = await check();
    final now = c.now;
    await _settings.set(_markKey, now.toIso8601String());
    await writeAudit(
      _db,
      action: 'clock.acknowledged',
      at: now.toUtc(),
      userId: userId,
      detailsJson: jsonEncode({
        'previous_mark': c.lastSeen?.toIso8601String(),
        'behind_minutes': c.behind.inMinutes,
      }),
    );
  }
}
