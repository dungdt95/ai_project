// Thống kê nấu ăn (PLAN_PHASE3 §4.1). Hàm thuần nhận `now`, không đọc đồng hồ.

import '../core/utils/week_dates.dart';
import 'stats_settings.dart';

/// Một dòng `cooking_logs` đủ cho thống kê.
class CookLog {
  const CookLog({
    required this.recipeId,
    required this.cookedAtMs,
    required this.servings,
  });

  final String recipeId;
  final int cookedAtMs;
  final int servings;
}

enum StatsRange {
  week('Tuần này'),
  month('Tháng này'),
  all('Toàn bộ');

  const StatsRange(this.label);

  final String label;
}

class PeriodStats {
  const PeriodStats({
    required this.cookCount,
    required this.servings,
    required this.distinctDishes,
    required this.savingsVnd,
  });

  /// Số lần nấu.
  final int cookCount;

  /// Tổng số suất.
  final int servings;
  final int distinctDishes;

  /// Ước tính = số suất × max(0, giá ăn ngoài − chi phí tự nấu).
  final int savingsVnd;
}

class WeekBar {
  const WeekBar({
    required this.weekStart,
    required this.count,
    required this.isCurrent,
  });

  final DateTime weekStart;
  final int count;
  final bool isCurrent;

  /// Nhãn trục, vd "T2 02/12".
  String get label {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'T2 ${two(weekStart.day)}/${two(weekStart.month)}';
  }
}

class CookingStats {
  const CookingStats({
    required this.currentStreak,
    required this.longestStreak,
    required this.cookedToday,
    required this.totalCooks,
    required this.conqueredDishes,
    required this.newDishesThisMonth,
    required this.periods,
    required this.weeks,
  });

  /// Số ngày nấu liên tiếp kết thúc hôm nay hoặc hôm qua.
  final int currentStreak;
  final int longestStreak;
  final bool cookedToday;
  final int totalCooks;

  /// Số `recipe_id` khác nhau từng nấu (kể cả món đã xoá khỏi thư viện).
  final int conqueredDishes;
  final int newDishesThisMonth;
  final Map<StatsRange, PeriodStats> periods;

  /// 8 tuần, cũ nhất trước; phần tử cuối là tuần hiện tại.
  final List<WeekBar> weeks;

  PeriodStats period(StatsRange r) => periods[r]!;
}

const int weeksInChart = 8;

/// Số ngày kể từ epoch của ngày lịch (y, m, d) — không phụ thuộc giờ mùa hè.
int _dayNumber(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

CookingStats computeCookingStats(
  List<CookLog> logs,
  DateTime now,
  StatsSettings settings,
) {
  final today = _dayNumber(now);
  final monday = _dayNumber(mondayOf(now));

  final days = <int>{};
  final firstCooked = <String, int>{};
  final dayOf = <CookLog, int>{};
  for (final l in logs) {
    final t = DateTime.fromMillisecondsSinceEpoch(l.cookedAtMs);
    final d = _dayNumber(t);
    dayOf[l] = d;
    days.add(d);
    final prev = firstCooked[l.recipeId];
    if (prev == null || l.cookedAtMs < prev) {
      firstCooked[l.recipeId] = l.cookedAtMs;
    }
  }

  // Streak dài nhất: chuỗi ngày liên tiếp dài nhất.
  final sorted = days.toList()..sort();
  var longest = 0;
  var run = 0;
  int? prevDay;
  for (final d in sorted) {
    run = prevDay != null && d == prevDay + 1 ? run + 1 : 1;
    if (run > longest) longest = run;
    prevDay = d;
  }

  // Streak hiện tại: chưa nấu hôm nay thì tính từ hôm qua (chưa mất chuỗi).
  var current = 0;
  final cookedToday = days.contains(today);
  var cursor = cookedToday
      ? today
      : (days.contains(today - 1) ? today - 1 : null);
  while (cursor != null && days.contains(cursor)) {
    current++;
    cursor--;
  }

  final monthStartMs = DateTime(now.year, now.month).millisecondsSinceEpoch;
  final nextMonthMs = DateTime(now.year, now.month + 1).millisecondsSinceEpoch;
  var newThisMonth = 0;
  for (final ms in firstCooked.values) {
    if (ms >= monthStartMs && ms < nextMonthMs) newThisMonth++;
  }

  PeriodStats periodOf(bool Function(CookLog l) inRange) {
    var count = 0;
    var servings = 0;
    final dishes = <String>{};
    for (final l in logs) {
      if (!inRange(l)) continue;
      count++;
      servings += l.servings < 0 ? 0 : l.servings;
      dishes.add(l.recipeId);
    }
    return PeriodStats(
      cookCount: count,
      servings: servings,
      distinctDishes: dishes.length,
      savingsVnd: servings * settings.savingPerServing,
    );
  }

  bool inMonth(CookLog l) =>
      l.cookedAtMs >= monthStartMs && l.cookedAtMs < nextMonthMs;
  bool inWeek(CookLog l) {
    final d = dayOf[l]!;
    return d >= monday && d <= monday + 6;
  }

  final counts = List<int>.filled(weeksInChart, 0);
  for (final l in logs) {
    final offset = dayOf[l]! - monday; // < 0: các tuần trước
    final weeksBack = offset >= 0 ? 0 : ((-offset + 6) ~/ 7);
    if (offset > 6) continue; // tương lai sau tuần này: bỏ khỏi biểu đồ
    if (weeksBack < weeksInChart) counts[weeksInChart - 1 - weeksBack]++;
  }
  final thisMonday = mondayOf(now);
  final weeks = [
    for (var i = 0; i < weeksInChart; i++)
      WeekBar(
        weekStart: addDays(thisMonday, -7 * (weeksInChart - 1 - i)),
        count: counts[i],
        isCurrent: i == weeksInChart - 1,
      ),
  ];

  return CookingStats(
    currentStreak: current,
    longestStreak: longest,
    cookedToday: cookedToday,
    totalCooks: logs.length,
    conqueredDishes: firstCooked.length,
    newDishesThisMonth: newThisMonth,
    periods: {
      StatsRange.week: periodOf(inWeek),
      StatsRange.month: periodOf(inMonth),
      StatsRange.all: periodOf((_) => true),
    },
    weeks: weeks,
  );
}
