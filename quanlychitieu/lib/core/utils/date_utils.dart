/// Cộng [months] tháng vào [date]; ngày vượt quá cuối tháng đích thì kẹp về ngày cuối
/// tháng (31/1 + 1 tháng = 28/2 hoặc 29/2).
DateTime addMonths(DateTime date, int months) {
  final total = date.year * 12 + (date.month - 1) + months;
  final year = total ~/ 12;
  final month = total % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, date.day > lastDay ? lastDay : date.day);
}

/// Số tháng tròn từ [start] đến [end] (không âm). 31/1 → 28/2 tính là 1 tháng.
int monthsBetween(DateTime start, DateTime end) {
  var months = (end.year - start.year) * 12 + (end.month - start.month);
  if (months > 0 && addMonths(start, months).isAfter(end)) months--;
  return months < 0 ? 0 : months;
}

/// Thời điểm gửi thông báo: 08:00 sáng ngày (đáo hạn − [reminderDays]).
DateTime reminderDateTime(DateTime due, int reminderDays) =>
    DateTime(due.year, due.month, due.day - reminderDays, 8);
