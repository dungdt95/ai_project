const defaultGameDurationMs = 60000;

/// Một lượt chơi tính giờ (Ghép Kanji 60 s, Chia thể 60 s). Thời gian còn lại luôn tính từ mốc bắt đầu và "bây giờ"
/// lấy qua `Clock` (DEV_RULES §8.7), không cộng dồn tick — ra nền/khoá màn hình rồi quay lại vẫn đúng.
class TimedRound {
  const TimedRound({required this.startMs, this.durationMs = defaultGameDurationMs});

  /// Epoch ms UTC lúc bắt đầu.
  final int startMs;
  final int durationMs;

  /// Còn lại bao nhiêu ms, kẹp trong [0, durationMs] (đồng hồ lùi không làm tăng thêm giờ).
  int remainingMs(int nowMs) => (startMs + durationMs - nowMs).clamp(0, durationMs);

  int elapsedMs(int nowMs) => durationMs - remainingMs(nowMs);

  bool isOver(int nowMs) => remainingMs(nowMs) <= 0;

  /// Số giây còn lại làm tròn lên (hiển thị 60 → 0).
  int remainingSeconds(int nowMs) => (remainingMs(nowMs) / 1000).ceil();
}
