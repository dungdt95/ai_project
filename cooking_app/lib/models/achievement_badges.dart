// Huy hiệu tính từ dữ liệu, không lưu (PLAN_PHASE3 §4.2). Thuần Dart.

import '../core/utils/week_dates.dart';
import 'cooking_stats.dart';
import 'skill.dart';

class BadgeStatus {
  const BadgeStatus({
    required this.id,
    required this.name,
    required this.description,
    required this.current,
    required this.target,
    required this.unit,
  });

  final String id;
  final String name;
  final String description;
  final int current;
  final int target;

  /// Đơn vị hiển thị trong tiến độ ("ngày", "món"...).
  final String unit;

  bool get earned => current >= target;

  /// Tiến độ, tối đa bằng đích: "4/7 ngày".
  String get progressLabel =>
      '${current > target ? target : current}/$target $unit';
}

/// Số ô thực đơn nhiều nhất trong một tuần (T2–CN); ngày sai định dạng bị bỏ qua.
int maxPlanEntriesInWeek(Iterable<String> dateKeys) {
  final perWeek = <String, int>{};
  for (final k in dateKeys) {
    final d = parseDateKey(k);
    if (d == null) continue;
    final week = dateKey(mondayOf(d));
    perWeek[week] = (perWeek[week] ?? 0) + 1;
  }
  var best = 0;
  for (final n in perWeek.values) {
    if (n > best) best = n;
  }
  return best;
}

/// [levels]: tiến độ theo mã cấp (`level-1`...). [journalNotes]: số nhật ký có ảnh
/// hoặc ghi chú. [planWeekEntries]: số ô thực đơn của tuần nhiều nhất.
List<BadgeStatus> computeBadges({
  required CookingStats stats,
  required Map<String, LevelProgress> levels,
  required int journalNotes,
  required int planWeekEntries,
}) {
  BadgeStatus level(String id, String name, String desc) {
    final p = levels[id];
    final total = p?.total ?? 0;
    return BadgeStatus(
      id: id,
      name: name,
      description: desc,
      // Cấp không tồn tại/rỗng: không bao giờ đạt.
      current: total == 0 ? 0 : p!.done,
      target: total == 0 ? 1 : total,
      unit: 'kỹ năng',
    );
  }

  return [
    BadgeStatus(
      id: 'first-cook',
      name: 'Bữa đầu tiên',
      description: 'Nấu xong món đầu tiên.',
      current: stats.totalCooks,
      target: 1,
      unit: 'lần nấu',
    ),
    BadgeStatus(
      id: 'streak-3',
      name: 'Lửa nhỏ',
      description: 'Nấu 3 ngày liên tiếp.',
      current: stats.longestStreak,
      target: 3,
      unit: 'ngày',
    ),
    BadgeStatus(
      id: 'streak-7',
      name: 'Lửa đều',
      description: 'Nấu 7 ngày liên tiếp.',
      current: stats.longestStreak,
      target: 7,
      unit: 'ngày',
    ),
    BadgeStatus(
      id: 'streak-30',
      name: 'Bếp không tắt',
      description: 'Nấu 30 ngày liên tiếp.',
      current: stats.longestStreak,
      target: 30,
      unit: 'ngày',
    ),
    BadgeStatus(
      id: 'dishes-10',
      name: 'Mười món',
      description: 'Nấu 10 món khác nhau.',
      current: stats.conqueredDishes,
      target: 10,
      unit: 'món',
    ),
    BadgeStatus(
      id: 'dishes-25',
      name: 'Đầu bếp nhà',
      description: 'Nấu 25 món khác nhau.',
      current: stats.conqueredDishes,
      target: 25,
      unit: 'món',
    ),
    level('level-1', 'Vững nền', 'Hoàn thành mọi kỹ năng Cấp 1.'),
    level('level-2', 'Cơm nhà chuẩn vị', 'Hoàn thành mọi kỹ năng Cấp 2.'),
    level('level-3', 'Tay nghề cao', 'Hoàn thành mọi kỹ năng Cấp 3.'),
    BadgeStatus(
      id: 'journal-10',
      name: 'Người ghi chép',
      description: 'Có 10 nhật ký kèm ảnh hoặc ghi chú.',
      current: journalNotes,
      target: 10,
      unit: 'nhật ký',
    ),
    BadgeStatus(
      id: 'planner',
      name: 'Người lên kế hoạch',
      description: 'Có một tuần thực đơn từ 10 ô trở lên.',
      current: planWeekEntries,
      target: 10,
      unit: 'ô thực đơn',
    ),
  ];
}
