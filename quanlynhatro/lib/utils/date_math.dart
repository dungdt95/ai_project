// Tính toán ngày tháng thuần Dart (không import Flutter).

/// Cộng [months] tháng vào [d], ngày vượt quá tháng đích thì lùi về ngày cuối
/// tháng (31/01 + 1 tháng = 28 hoặc 29/02). Giữ nguyên phần giờ/phút.
DateTime addMonthsSafe(DateTime d, int months) {
  final total = d.year * 12 + (d.month - 1) + months;
  final y = total ~/ 12;
  final m = total % 12 + 1;
  final lastDay = DateTime(y, m + 1, 0).day;
  final day = d.day > lastDay ? lastDay : d.day;
  return DateTime(y, m, day, d.hour, d.minute, d.second);
}

/// Ngày hết hạn mới khi gia hạn nhanh +[months] tháng.
/// Quy tắc: tính từ `max(ngày hết hạn hiện tại, hôm nay)` — HĐ đã quá hạn
/// thì gia hạn tính từ hôm nay; HĐ chưa tới hạn thì nối tiếp ngày hết hạn.
DateTime extendedContractEnd(
    DateTime? currentEnd, int months, DateTime today) {
  final t = DateTime(today.year, today.month, today.day);
  var base = t;
  if (currentEnd != null) {
    final e = DateTime(currentEnd.year, currentEnd.month, currentEnd.day);
    if (e.isAfter(t)) base = e;
  }
  return addMonthsSafe(base, months);
}
