/// Khoảng [start, end) của "ngày địa phương" chứa [nowUtc], tính bằng epoch ms UTC.
/// [utcOffset] chỉ để test (giả lập múi giờ); mặc định dùng múi giờ máy.
({int start, int end}) localDayRangeMs(DateTime nowUtc, {Duration? utcOffset}) {
  if (utcOffset == null) {
    final l = nowUtc.toLocal();
    return (
      start: DateTime(l.year, l.month, l.day).millisecondsSinceEpoch,
      end: DateTime(l.year, l.month, l.day + 1).millisecondsSinceEpoch,
    );
  }
  final s = nowUtc.toUtc().add(utcOffset);
  final startUtc = DateTime.utc(s.year, s.month, s.day).subtract(utcOffset);
  return (start: startUtc.millisecondsSinceEpoch, end: startUtc.add(const Duration(days: 1)).millisecondsSinceEpoch);
}
