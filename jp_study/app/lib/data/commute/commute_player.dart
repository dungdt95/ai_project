import 'commute_models.dart';

/// Trình phát Nghe rảnh tay mà UI dùng. Có bản thật (phát nền + thông báo media) và bản giả cho test.
abstract interface class CommutePlayer {
  CommuteState get state;

  Stream<CommuteState> get states;

  /// Bắt đầu phát [playlist] từ mục đầu (thay phiên đang chạy nếu có).
  Future<void> start(CommutePlaylist playlist);

  Future<void> pause();

  Future<void> resume();

  /// Bỏ qua phần còn lại của mục hiện tại.
  Future<void> next();

  Future<void> stop();

  /// Áp dụng ngay cho bước kế tiếp; tự kẹp về giới hạn cho phép.
  void setSpeed(double speed);

  void setGap(Duration gap);

  /// Hẹn giờ tắt sau [minutes] phút (tính từ mốc `Clock`); `null` = huỷ hẹn.
  void setSleepTimer(int? minutes);

  Duration? get sleepRemaining;

  Future<void> dispose();
}

extension CommutePlayerStop on CommutePlayer {
  /// Dừng nếu đang chạy; không làm gì khi rảnh. Dùng khi phòng thi / audio gói cần loa.
  Future<void> stopIfActive() async {
    if (state.isActive) await stop();
  }
}
