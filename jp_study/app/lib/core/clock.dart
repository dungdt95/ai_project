/// Nguồn thời gian duy nhất của app (DEV_RULES §3.5): mọi chỗ cần "bây giờ" đi qua đây để test được.
abstract interface class Clock {
  /// Thời điểm hiện tại (UTC).
  DateTime now();
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now().toUtc();
}

extension ClockEpoch on Clock {
  /// Epoch millisecond UTC — định dạng lưu trong DB.
  int nowMs() => now().millisecondsSinceEpoch;
}
