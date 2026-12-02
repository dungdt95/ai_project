import 'date_utils.dart';

class RecurrenceFrequency {
  static const monthly = 'monthly';
  static const weekly = 'weekly';
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Ngày [dayOfPeriod] của tháng ([year], [month]); kẹp về cuối tháng (31 → 28/29/30).
/// Luôn tính từ ngày gốc nên 31/1 → 28/2 → 31/3, không bị trôi.
DateTime _monthlyDate(int year, int month, int dayOfPeriod) {
  final last = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, dayOfPeriod > last ? last : dayOfPeriod);
}

/// Lần đến hạn đầu tiên **sau** [after] (không tính chính [after]).
/// monthly: [dayOfPeriod] 1..31; weekly: 1..7 với Thứ 2 = 1 (trùng `DateTime.weekday`).
DateTime nextOccurrence(DateTime after, String frequency, int dayOfPeriod) {
  final base = _dateOnly(after);
  if (frequency == RecurrenceFrequency.weekly) {
    var diff = (dayOfPeriod - base.weekday) % 7;
    if (diff == 0) diff = 7;
    return DateTime(base.year, base.month, base.day + diff);
  }
  final thisMonth = _monthlyDate(base.year, base.month, dayOfPeriod);
  if (thisMonth.isAfter(base)) return thisMonth;
  final next = addMonths(DateTime(base.year, base.month, 1), 1);
  return _monthlyDate(next.year, next.month, dayOfPeriod);
}

/// Lần đến hạn đầu tiên **từ** [start] trở đi (gồm cả [start] nếu đúng lịch).
DateTime firstOccurrence(DateTime start, String frequency, int dayOfPeriod) {
  final base = _dateOnly(start);
  return nextOccurrence(DateTime(base.year, base.month, base.day - 1), frequency, dayOfPeriod);
}
