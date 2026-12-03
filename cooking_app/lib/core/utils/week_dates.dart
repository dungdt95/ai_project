// Ngày trong thực đơn lưu dạng 'YYYY-MM-DD' giờ địa phương; tuần bắt đầu Thứ 2.

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// null nếu chuỗi không đúng dạng hoặc ngày không tồn tại (vd 2026-02-30).
DateTime? parseDateKey(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final date = DateTime(y, mo, d);
  if (date.year != y || date.month != mo || date.day != d) return null;
  return date;
}

/// 00:00 địa phương của ngày [d] cộng [days] (an toàn qua cuối tháng/năm/giờ mùa hè).
DateTime addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

/// Thứ 2 của tuần chứa [d] (00:00 địa phương).
DateTime mondayOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - DateTime.monday));

/// 7 ngày Thứ 2 → Chủ nhật của tuần bắt đầu từ [monday].
List<DateTime> weekDays(DateTime monday) => [
  for (var i = 0; i < 7; i++) addDays(monday, i),
];

const _weekdayNames = [
  'Thứ 2',
  'Thứ 3',
  'Thứ 4',
  'Thứ 5',
  'Thứ 6',
  'Thứ 7',
  'Chủ nhật',
];

String weekdayLabel(DateTime d) => _weekdayNames[d.weekday - 1];

String shortDate(DateTime d) => '${d.day}/${d.month}';
