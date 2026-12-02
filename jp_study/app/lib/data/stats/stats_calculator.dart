import '../srs/srs_scheduler.dart';

/// Tính toán thống kê THUẦN (không DB/Flutter) để test được. Ngày luôn là "ngày địa phương" (xem [localDate]).

/// Ngày địa phương của [ms] (epoch UTC), trả về `DateTime.utc(y, m, d)` làm khoá ngày thuần.
/// [utcOffset] chỉ để test; null = múi giờ máy.
DateTime localDate(int ms, {Duration? utcOffset}) {
  final utc = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  final l = utcOffset == null ? utc.toLocal() : utc.add(utcOffset);
  return DateTime.utc(l.year, l.month, l.day);
}

/// Số lượt ôn theo ngày địa phương.
Map<DateTime, int> countByDay(Iterable<int> reviewedAtMs, {Duration? utcOffset}) {
  final out = <DateTime, int>{};
  for (final ms in reviewedAtMs) {
    final d = localDate(ms, utcOffset: utcOffset);
    out[d] = (out[d] ?? 0) + 1;
  }
  return out;
}

/// Chuỗi ngày học liên tiếp. [current] đếm lùi từ [today]; nếu hôm nay chưa ôn thì chuỗi vẫn còn nếu hôm qua có ôn
/// (người dùng còn cả ngày để giữ chuỗi). [longest] là chuỗi dài nhất từng có.
({int current, int longest}) studyStreak(Set<DateTime> days, DateTime today) {
  const one = Duration(days: 1);
  var current = 0;
  var d = days.contains(today) ? today : today.subtract(one);
  while (days.contains(d)) {
    current++;
    d = d.subtract(one);
  }
  final sorted = days.toList()..sort();
  var longest = 0, run = 0;
  DateTime? prev;
  for (final day in sorted) {
    run = prev != null && day.difference(prev) == one ? run + 1 : 1;
    if (run > longest) longest = run;
    prev = day;
  }
  return (current: current, longest: longest);
}

class HeatCell {
  const HeatCell({required this.date, required this.count, required this.level});

  final DateTime date;
  final int count;

  /// 0 (không ôn) … 4 (nhiều nhất).
  final int level;
}

/// Lưới heatmap: `weeks[w][dow]` với dow 0 = Thứ Hai … 6 = Chủ Nhật; ô sau [today] là null.
/// Cột cuối là tuần chứa [today]; tổng [weeks] cột.
List<List<HeatCell?>> buildHeatmap(Map<DateTime, int> counts, DateTime today, {int weeks = 20}) {
  final monday = today.subtract(Duration(days: today.weekday - DateTime.monday));
  final first = monday.subtract(Duration(days: 7 * (weeks - 1)));
  var maxCount = 0;
  for (var i = 0; i < weeks * 7; i++) {
    final c = counts[first.add(Duration(days: i))] ?? 0;
    if (c > maxCount) maxCount = c;
  }
  int levelOf(int c) => c == 0 || maxCount == 0 ? 0 : (c * 4 / maxCount).ceil().clamp(1, 4);
  return [
    for (var w = 0; w < weeks; w++)
      [
        for (var dow = 0; dow < 7; dow++)
          () {
            final date = first.add(Duration(days: w * 7 + dow));
            if (date.isAfter(today)) return null;
            final c = counts[date] ?? 0;
            return HeatCell(date: date, count: c, level: levelOf(c));
          }(),
      ],
  ];
}

/// Tỷ lệ nhớ = số lượt rating ≥ 2 (Hard/Good/Easy) / tổng lượt; null nếu chưa có lượt nào.
double? retentionRate(Iterable<int> ratings) {
  var total = 0, ok = 0;
  for (final r in ratings) {
    total++;
    if (r >= SrsRating.hard) ok++;
  }
  return total == 0 ? null : ok / total;
}

/// Số thẻ theo trạng thái gộp để hiển thị.
class CardStateCounts {
  const CardStateCounts({this.fresh = 0, this.learning = 0, this.review = 0});

  /// Thẻ mới (chưa học).
  final int fresh;

  /// Đang học + học lại.
  final int learning;

  /// Đã vào ôn tập dài hạn.
  final int review;

  int get total => fresh + learning + review;
}

CardStateCounts groupCardStates(Map<int, int> byState) => CardStateCounts(
  fresh: byState[SrsStates.newCard] ?? 0,
  learning: (byState[SrsStates.learning] ?? 0) + (byState[SrsStates.relearning] ?? 0),
  review: byState[SrsStates.review] ?? 0,
);

/// Một lần thi để vẽ biểu đồ điểm.
class ExamScorePoint {
  const ExamScorePoint({required this.examUid, required this.takenAt, required this.score, required this.passed});

  final String examUid;
  final DateTime takenAt;
  final int score;
  final bool passed;
}

/// Lọc theo đề ([examUid] null = mọi đề) và sắp theo thời gian tăng dần.
List<ExamScorePoint> scoreSeries(Iterable<ExamScorePoint> all, {String? examUid}) =>
    all.where((p) => examUid == null || p.examUid == examUid).toList()..sort((a, b) => a.takenAt.compareTo(b.takenAt));

/// Nhắc sao lưu: chưa từng sao lưu (mà đã có dữ liệu) hoặc lần cuối quá [maxAge].
bool shouldRemindBackup({
  required DateTime? lastBackupAt,
  required DateTime now,
  required bool hasData,
  Duration maxAge = const Duration(days: 7),
}) {
  if (!hasData) return false;
  return lastBackupAt == null || now.difference(lastBackupAt) > maxAge;
}
