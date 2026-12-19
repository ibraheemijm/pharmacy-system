// Detects a device clock set back in time (P6-03, D-042). Pure.
//
// FEFO, expiry dates, shifts and reports all trust the clock, so a clock moved
// back (to sell expired stock, hide sales, reopen a period) must be noticed.
// We keep a high-water mark of the latest time the app has seen; a "now"
// earlier than that mark by more than [tolerance] is suspicious.

const clockTolerance = Duration(minutes: 10);

class ClockCheck {
  const ClockCheck({
    required this.suspicious,
    required this.now,
    this.lastSeen,
    this.behind = Duration.zero,
  });

  final bool suspicious;
  final DateTime now;
  final DateTime? lastSeen;

  /// How far "now" is behind the high-water mark (zero when fine).
  final Duration behind;
}

ClockCheck checkClock({
  required DateTime now,
  required DateTime? lastSeen,
  Duration tolerance = clockTolerance,
}) {
  if (lastSeen == null) return ClockCheck(suspicious: false, now: now);
  final behind = lastSeen.difference(now);
  if (behind > tolerance) {
    return ClockCheck(
      suspicious: true,
      now: now,
      lastSeen: lastSeen,
      behind: behind,
    );
  }
  return ClockCheck(suspicious: false, now: now, lastSeen: lastSeen);
}

/// "3 ساعات و 10 دقائق" style text for the warning banner.
String describeBehind(Duration d) {
  final days = d.inDays;
  final hours = d.inHours % 24;
  final minutes = d.inMinutes % 60;
  final parts = <String>[
    if (days > 0) '$days يوم',
    if (hours > 0) '$hours ساعة',
    if (minutes > 0 || (days == 0 && hours == 0)) '$minutes دقيقة',
  ];
  return parts.join(' و ');
}
