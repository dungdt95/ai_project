/// Hành động tương ứng khi người dùng chạm vào vùng nội dung ở chế độ cuộn dọc.
enum ScrollGestureAction {
  none,
  toggleBars,
  stopAutoScroll,
  startAutoScroll,
  resumeAutoScroll,
}

/// Logic thuần cho tính năng tự động cuộn dọc (không phụ thuộc Flutter).
class AutoScrollLogic {
  const AutoScrollLogic._();

  static const double minSpeed = 10.0;
  static const double maxSpeed = 200.0;
  static const double defaultSpeed = 50.0;
  static const double speedStep = 10.0;
  static const double baseSpeed = 50.0;
  static const int stepDurationMs = 250;

  /// Giới hạn tốc độ trong `[minSpeed, maxSpeed]`; giá trị không hữu hạn
  /// (`NaN`, `Infinity`) trả về [defaultSpeed].
  static double clampSpeed(double speed) {
    if (!speed.isFinite) return defaultSpeed;
    if (speed < minSpeed) return minSpeed;
    if (speed > maxSpeed) return maxSpeed;
    return speed;
  }

  /// Tăng tốc độ thêm [speedStep] và giới hạn tối đa [maxSpeed].
  static double increaseSpeed(double current) =>
      clampSpeed(clampSpeed(current) + speedStep);

  /// Giảm tốc độ đi [speedStep] và giới hạn tối thiểu [minSpeed].
  static double decreaseSpeed(double current) =>
      clampSpeed(clampSpeed(current) - speedStep);

  /// Số pixel cần cuộn trong một nhịp [durationMs] ở tốc độ [speedPxPerSec].
  static double stepOffsetPx(double speedPxPerSec, int durationMs) {
    if (durationMs <= 0) return 0.0;
    return clampSpeed(speedPxPerSec) * (durationMs / 1000.0);
  }

  /// Định dạng nhãn tốc độ so với tốc độ chuẩn [baseSpeed], ví dụ `1.0x`.
  static String formatSpeedLabel(double speedPxPerSec) =>
      '${(clampSpeed(speedPxPerSec) / baseSpeed).toStringAsFixed(1)}x';

  /// Chính sách giữ sáng màn hình: bật nếu cài đặt chung bật hoặc đang tự cuộn.
  static bool shouldKeepScreenOn({
    required bool settingKeepScreenOn,
    required bool autoScrolling,
  }) => settingKeepScreenOn || autoScrolling;

  /// Xác định hành động khi người dùng chạm 1 lần ở chế độ cuộn dọc.
  static ScrollGestureAction onSingleTap({
    required bool autoScrollActive,
    required bool autoScrollPaused,
  }) {
    if (autoScrollActive && !autoScrollPaused) {
      return ScrollGestureAction.stopAutoScroll;
    }
    return ScrollGestureAction.toggleBars;
  }

  /// Xác định hành động khi người dùng chạm 2 lần ở chế độ cuộn dọc.
  static ScrollGestureAction onDoubleTap({
    required bool pageMode,
    required bool autoScrollActive,
    required bool autoScrollPaused,
  }) {
    if (pageMode || (autoScrollActive && !autoScrollPaused)) {
      return ScrollGestureAction.none;
    }
    if (autoScrollActive && autoScrollPaused) {
      return ScrollGestureAction.resumeAutoScroll;
    }
    return ScrollGestureAction.startAutoScroll;
  }
}
