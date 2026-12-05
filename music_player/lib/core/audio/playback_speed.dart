/// Các mức tốc độ phát cho người dùng chọn.
const playbackSpeeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

const minPlaybackSpeed = 0.5;
const maxPlaybackSpeed = 2.0;

/// Giới hạn [speed] trong khoảng hỗ trợ; giá trị không hợp lệ (NaN, <= 0) về 1.0.
double clampSpeed(double speed) {
  if (speed.isNaN || speed <= 0) return 1.0;
  return speed.clamp(minPlaybackSpeed, maxPlaybackSpeed).toDouble();
}

/// Nhãn hiển thị, ví dụ `1.0x`, `0.75x`.
String speedLabel(double speed) {
  final s = speed.toStringAsFixed(2);
  final trimmed = s.endsWith('0') ? s.substring(0, s.length - 1) : s;
  return '${trimmed}x';
}
