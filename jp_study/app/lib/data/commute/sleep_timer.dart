import '../../core/clock.dart';

/// Hẹn giờ tắt tính từ MỐC thời gian của [Clock] (không cộng dồn tick — DEV_RULES §8.7).
class SleepTimer {
  SleepTimer(this.clock);

  final Clock clock;
  int? _deadlineMs;

  bool get isActive => _deadlineMs != null;

  void start(int minutes) => _deadlineMs = clock.nowMs() + minutes * Duration.millisecondsPerMinute;

  void cancel() => _deadlineMs = null;

  bool get isExpired => _deadlineMs != null && clock.nowMs() >= _deadlineMs!;

  /// Còn bao lâu (không âm); `null` khi không hẹn giờ.
  Duration? get remaining {
    final d = _deadlineMs;
    if (d == null) return null;
    final left = d - clock.nowMs();
    return Duration(milliseconds: left < 0 ? 0 : left);
  }
}
