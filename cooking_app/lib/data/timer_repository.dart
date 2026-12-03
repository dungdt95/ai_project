import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/active_timer.dart';

/// Kết quả khôi phục: timer còn dùng được và timer đã hết quá lâu bị bỏ.
class RestoredTimers {
  const RestoredTimers(this.kept, this.dropped);
  final List<ActiveTimer> kept;
  final List<ActiveTimer> dropped;
}

class TimerRepository {
  TimerRepository(this._prefs);

  static const String prefsKey = 'active_timers';

  /// Timer đã hết quá 10 phút thì bỏ khi mở lại app.
  static const int expiredGraceMs = 10 * 60 * 1000;

  final SharedPreferences _prefs;

  RestoredTimers restore(int nowMs) {
    final raw = _prefs.getString(prefsKey);
    if (raw == null) return const RestoredTimers([], []);
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const RestoredTimers([], []);
    }
    if (decoded is! List) return const RestoredTimers([], []);
    final kept = <ActiveTimer>[];
    final dropped = <ActiveTimer>[];
    for (final item in decoded) {
      final t = ActiveTimer.tryParse(item);
      if (t == null) continue;
      if (nowMs - t.endAtMs > expiredGraceMs) {
        dropped.add(t);
      } else {
        kept.add(t);
      }
    }
    return RestoredTimers(kept, dropped);
  }

  Future<void> save(List<ActiveTimer> timers) => _prefs.setString(
    prefsKey,
    jsonEncode([for (final t in timers) t.toJson()]),
  );
}
