import '../stats/stats_calculator.dart';

/// Logic thuần (không DB/Flutter) cho mục tiêu ngày và chuỗi có băng bảo vệ (M6.5).
/// Ngày luôn là "ngày địa phương" dạng `DateTime.utc(y, m, d)` (xem [localDate]).

const maxStreakFreezes = 3;
const freezeAwardEveryDays = 7;
const _oneDay = Duration(days: 1);

/// Khoá ngày `YYYY-MM-DD` lưu trong `streak_freeze_days`.
String dayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// Ngược của [dayKey]; null nếu chuỗi sai dạng.
DateTime? parseDayKey(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (m == null) return null;
  return DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// Ngày đạt mục tiêu: số lượt ôn trong ngày >= [goal].
Set<DateTime> goalDays(Map<DateTime, int> countsByDay, int goal) => {
  for (final e in countsByDay.entries)
    if (goal > 0 && e.value >= goal) e.key,
};

/// Các ngày cần dùng băng: mọi ngày lỡ từ sau ngày giữ chuỗi gần nhất (trước [today]) đến hôm qua.
/// **Tất cả hoặc không**: số ngày lỡ > [freezesAvailable] thì chuỗi đứt dù sao → không tiêu băng nào (giữ băng cho
/// chuỗi mới). Rỗng nếu chưa từng có chuỗi hoặc không lỡ ngày nào. Idempotent: ngày đã băng nằm trong [keepDays].
List<DateTime> daysToFreeze({required Set<DateTime> keepDays, required DateTime today, required int freezesAvailable}) {
  if (freezesAvailable <= 0) return const [];
  DateTime? last;
  for (final d in keepDays) {
    if (d.isBefore(today) && (last == null || d.isAfter(last))) last = d;
  }
  if (last == null) return const [];
  final out = <DateTime>[];
  for (var d = last.add(_oneDay); d.isBefore(today); d = d.add(_oneDay)) {
    out.add(d);
    if (out.length > freezesAvailable) return const [];
  }
  return out;
}

/// Một mốc trong lịch sử mục tiêu: từ ngày [from] (gồm) mục tiêu là [goal].
typedef GoalEntry = ({DateTime from, int goal});

/// Lịch sử mục tiêu lưu ở `app_settings` dạng `1970-01-01:30,2026-11-20:60`. Mục sai dạng bị bỏ qua.
String encodeGoalHistory(List<GoalEntry> h) => [for (final e in h) '${dayKey(e.from)}:${e.goal}'].join(',');

List<GoalEntry> decodeGoalHistory(String? s) {
  final out = <GoalEntry>[];
  for (final part in (s ?? '').split(',')) {
    final i = part.lastIndexOf(':');
    if (i <= 0) continue;
    final day = parseDayKey(part.substring(0, i));
    final goal = int.tryParse(part.substring(i + 1));
    if (day != null && goal != null && goal > 0) out.add((from: day, goal: goal));
  }
  return out..sort((a, b) => a.from.compareTo(b.from));
}

/// Ghi nhận đổi mục tiêu thành [newGoal] từ [today]. Lịch sử rỗng → thêm mốc gốc [oldGoal] cho mọi ngày trước,
/// để đổi mục tiêu **không áp ngược** lên ngày đã qua. Đổi nhiều lần trong ngày → giữ lần cuối.
List<GoalEntry> withGoalChange(
  List<GoalEntry> history, {
  required DateTime today,
  required int oldGoal,
  required int newGoal,
}) {
  final h = <GoalEntry>[
    if (history.isEmpty) (from: DateTime.utc(1970), goal: oldGoal),
    for (final e in history)
      if (e.from.isBefore(today)) e,
  ];
  if (h.isEmpty || h.last.goal != newGoal) h.add((from: today, goal: newGoal));
  return h;
}

/// Mục tiêu áp dụng cho [day]: mốc gần nhất có `from <= day`; lịch sử rỗng → [fallback].
int goalOn(DateTime day, List<GoalEntry> history, int fallback) {
  var g = history.isEmpty ? fallback : history.first.goal;
  for (final e in history) {
    if (e.from.isAfter(day)) break;
    g = e.goal;
  }
  return g;
}

/// Ngày đạt mục tiêu, mỗi ngày so với mục tiêu **của chính ngày đó**; [today] luôn dùng [currentGoal].
Set<DateTime> goalDaysWithHistory(
  Map<DateTime, int> countsByDay, {
  required List<GoalEntry> history,
  required int currentGoal,
  required DateTime today,
}) => {
  for (final e in countsByDay.entries)
    if (e.value > 0 && e.value >= (e.key == today ? currentGoal : goalOn(e.key, history, currentGoal))) e.key,
};

/// Có tặng thêm 1 băng không: hôm nay đạt mục tiêu, chuỗi là bội của 7, chưa tặng hôm nay, chưa đủ trần.
bool shouldAwardFreeze({
  required bool todayAchieved,
  required int currentStreak,
  required String? lastAwardDay,
  required DateTime today,
  required int freezes,
}) =>
    todayAchieved &&
    currentStreak > 0 &&
    currentStreak % freezeAwardEveryDays == 0 &&
    lastAwardDay != dayKey(today) &&
    freezes < maxStreakFreezes;

/// Lời chào theo giờ địa phương.
String greetingForHour(int hour) {
  if (hour >= 5 && hour < 11) return 'Chào buổi sáng';
  if (hour >= 11 && hour < 14) return 'Chào buổi trưa';
  if (hour >= 14 && hour < 18) return 'Chào buổi chiều';
  return 'Chào buổi tối';
}
