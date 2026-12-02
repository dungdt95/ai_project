/// Ngày tìm thấy trong câu, kèm vị trí trên chuỗi đã chuẩn hóa.
class DateMatch {
  final DateTime date;
  final int start;
  final int end;
  const DateMatch(this.date, this.start, this.end);

  @override
  String toString() => 'DateMatch($date, $start-$end)';
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

bool _valid(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1) return false;
  return d <= DateTime(y, m + 1, 0).day;
}

/// Tìm ngày trong [folded] (đã qua `foldVietnamese`), tính theo [now]. Không thấy → null
/// (nơi gọi dùng hôm nay). Không bao giờ trả ngày sau [now].
///
/// Hỗ trợ: hôm nay/qua/kia, sáng|trưa|chiều|tối nay (và `... qua`), `ngày 15`,
/// `ngày 15 tháng 11`, `15/11`, `15/11/2026`, `thứ 6`, `thứ 2 tuần trước`, `chủ nhật`.
DateMatch? extractDate(String folded, DateTime now) {
  final today = _day(now);
  final matches = <DateMatch>[
    for (final m in [
      _relative(folded, today),
      _slashDate(folded, today),
      _dayOfMonth(folded, today),
      _weekday(folded, today),
    ])
      if (m != null) m,
  ];
  if (matches.isEmpty) return null;
  // Cùng vị trí (vd. "ngày 15/11" khớp cả hai mẫu) → lấy đoạn dài hơn.
  matches.sort((a, b) => a.start != b.start ? a.start - b.start : b.end - a.end);
  return matches.first;
}

DateMatch? _relative(String text, DateTime today) {
  final re = RegExp(r'\b(?:hom\s+(kia|qua|nay)|(?:sang|trua|chieu|toi|dem)\s+(nay|qua))(?![a-z])');
  final m = re.firstMatch(text);
  if (m == null) return null;
  final word = m[1] ?? m[2]!;
  final offset = switch (word) { 'kia' => -2, 'qua' => -1, _ => 0 };
  return DateMatch(today.add(Duration(days: offset)), m.start, m.end);
}

DateMatch? _slashDate(String text, DateTime today) {
  final re = RegExp(r'(?:\bngay\s*)?(?<!\d)(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?(?!\d)');
  for (final m in re.allMatches(text)) {
    final d = int.parse(m[1]!);
    final mo = int.parse(m[2]!);
    int y;
    if (m[3] != null) {
      y = int.parse(m[3]!);
      if (y < 100) y += 2000;
    } else {
      y = today.year;
    }
    if (!_valid(y, mo, d)) continue;
    var date = DateTime(y, mo, d);
    // Không ghi năm mà ngày còn ở tương lai → hiểu là năm trước.
    if (m[3] == null && date.isAfter(today)) {
      if (!_valid(y - 1, mo, d)) continue;
      date = DateTime(y - 1, mo, d);
    }
    if (date.isAfter(today)) continue;
    return DateMatch(date, m.start, m.end);
  }
  return null;
}

DateMatch? _dayOfMonth(String text, DateTime today) {
  final re = RegExp(r'\bngay\s*(\d{1,2})(?:\s*thang\s*(\d{1,2}))?(?!\d)');
  for (final m in re.allMatches(text)) {
    final d = int.parse(m[1]!);
    if (d < 1 || d > 31) continue;
    DateTime? date;
    if (m[2] != null) {
      final mo = int.parse(m[2]!);
      var y = today.year;
      if (!_valid(y, mo, d)) continue;
      date = DateTime(y, mo, d);
      if (date.isAfter(today)) {
        y -= 1;
        if (!_valid(y, mo, d)) continue;
        date = DateTime(y, mo, d);
      }
    } else {
      // Tháng hiện tại; chưa tới ngày đó thì lùi về tháng gần nhất có ngày đó.
      for (var back = 0; back < 12 && date == null; back++) {
        final first = DateTime(today.year, today.month - back, 1);
        if (!_valid(first.year, first.month, d)) continue;
        final cand = DateTime(first.year, first.month, d);
        if (!cand.isAfter(today)) date = cand;
      }
    }
    if (date == null) continue;
    return DateMatch(date, m.start, m.end);
  }
  return null;
}

const _weekdayWords = {
  'hai': 1, 'ba': 2, 'tu': 3, 'nam': 4, 'sau': 5, 'bay': 6,
  '2': 1, '3': 2, '4': 3, '5': 4, '6': 5, '7': 6,
};

DateMatch? _weekday(String text, DateTime today) {
  final re = RegExp(
      r'\b(?:thu\s*(2|3|4|5|6|7|hai|ba|tu|nam|sau|bay)|(chu\s*nhat)|\bcn)(?![a-z0-9])'
      r'(?:\s*(tuan\s*(?:truoc|qua|roi)))?');
  final m = re.firstMatch(text);
  if (m == null) return null;
  // Thứ 2 = 1 ... Chủ nhật = 7 (cùng quy ước DateTime.weekday).
  final wd = m[2] != null ? 7 : (m[1] != null ? _weekdayWords[m[1]!]! : 7);
  DateTime date;
  if (m[3] != null) {
    final monday = today.subtract(Duration(days: today.weekday - 1));
    date = monday.subtract(const Duration(days: 7)).add(Duration(days: wd - 1));
  } else {
    final diff = (today.weekday - wd) % 7;
    date = today.subtract(Duration(days: diff));
  }
  return DateMatch(date, m.start, m.end);
}
