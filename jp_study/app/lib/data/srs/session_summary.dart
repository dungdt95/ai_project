import '../gamification/combo_tracker.dart';
import 'session_planner.dart';
import 'srs_scheduler.dart';

/// Số liệu tổng kết một phiên ôn (thuần, M6.4).
class SessionSummary {
  const SessionSummary({
    required this.reviewed,
    required this.remembered,
    required this.maxCombo,
    required this.durationMs,
  });

  /// Số lượt chấm (thẻ học dở quay lại được tính mỗi lượt).
  final int reviewed;

  /// Số lượt rating >= Khó.
  final int remembered;
  final int maxCombo;

  /// Tổng thời gian, mỗi thẻ cắt trần 60 s.
  final int durationMs;

  /// % nhớ làm tròn; null khi chưa chấm thẻ nào.
  int? get rememberedPercent => reviewed == 0 ? null : (remembered * 100 / reviewed).round();
}

/// Thu thập kết quả từng lượt chấm trong phiên.
class SessionStatsCollector {
  final combo = ComboTracker();
  int _reviewed = 0, _remembered = 0, _durationMs = 0;

  int get reviewed => _reviewed;

  /// Trả số combo nếu vừa chạm mốc.
  int? add(int rating, int durationMs) {
    _reviewed++;
    if (rating >= SrsRating.hard) _remembered++;
    _durationMs += durationMs.clamp(0, maxCardDurationMs);
    return combo.recordRating(rating);
  }

  SessionSummary build() =>
      SessionSummary(reviewed: _reviewed, remembered: _remembered, maxCombo: combo.max, durationMs: _durationMs);
}

/// Dòng tiến độ mục tiêu ngày, vd `18 → 30/30 ✓` hoặc `5 → 12/30`.
String goalProgressText({required int before, required int after, required int goal}) =>
    '$before → ${after > goal ? goal : after}/$goal${after >= goal ? ' ✓' : ''}';

/// `75000` → `1 phút 15 giây`.
String formatDuration(int ms) {
  final s = (ms / 1000).round();
  if (s < 60) return '$s giây';
  final m = s ~/ 60, r = s % 60;
  return r == 0 ? '$m phút' : '$m phút $r giây';
}
