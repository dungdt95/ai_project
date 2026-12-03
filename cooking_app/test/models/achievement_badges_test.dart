import 'package:cooking_app/models/achievement_badges.dart';
import 'package:cooking_app/models/cooking_stats.dart';
import 'package:cooking_app/models/skill.dart';
import 'package:cooking_app/models/stats_settings.dart';
import 'package:flutter_test/flutter_test.dart';

CookingStats _stats({int streakLongest = 0, int dishes = 0, int cooks = 0}) {
  // Dựng log tổng hợp: mỗi ngày một log, món khác nhau theo [dishes].
  final logs = <CookLog>[];
  final base = DateTime(2026, 1, 1);
  final n = [streakLongest, dishes, cooks].reduce((a, b) => a > b ? a : b);
  for (var i = 0; i < n; i++) {
    // Cách ngày (gap) nếu ngoài phần streak để không tạo thêm chuỗi dài.
    final day = i < streakLongest
        ? i
        : streakLongest + (i - streakLongest) * 2 + 1;
    logs.add(
      CookLog(
        recipeId: 'r${i < dishes ? i : 0}',
        cookedAtMs: base.add(Duration(days: day)).millisecondsSinceEpoch,
        servings: 4,
      ),
    );
  }
  return computeCookingStats(
    logs,
    DateTime(2026, 12, 3),
    const StatsSettings(),
  );
}

BadgeStatus _badge(List<BadgeStatus> all, String id) =>
    all.firstWhere((b) => b.id == id);

List<BadgeStatus> _compute({
  CookingStats? stats,
  Map<String, LevelProgress> levels = const {},
  int notes = 0,
  int planWeek = 0,
}) => computeBadges(
  stats: stats ?? _stats(),
  levels: levels,
  journalNotes: notes,
  planWeekEntries: planWeek,
);

void main() {
  test('11 huy hiệu đúng id, không ai đạt khi chưa có dữ liệu', () {
    final all = _compute();
    expect(all.map((b) => b.id), [
      'first-cook',
      'streak-3',
      'streak-7',
      'streak-30',
      'dishes-10',
      'dishes-25',
      'level-1',
      'level-2',
      'level-3',
      'journal-10',
      'planner',
    ]);
    expect(all.any((b) => b.earned), isFalse);
  });

  test('first-cook: đạt khi ≥ 1 lần nấu', () {
    expect(
      _badge(_compute(stats: _stats(cooks: 1)), 'first-cook').earned,
      isTrue,
    );
    expect(_badge(_compute(), 'first-cook').progressLabel, '0/1 lần nấu');
  });

  test('streak-3/7/30 theo chuỗi DÀI NHẤT, có tiến độ', () {
    final s = _stats(streakLongest: 5);
    final all = _compute(stats: s);
    expect(_badge(all, 'streak-3').earned, isTrue);
    expect(_badge(all, 'streak-7').earned, isFalse);
    expect(_badge(all, 'streak-7').progressLabel, '5/7 ngày');
    expect(_badge(all, 'streak-30').progressLabel, '5/30 ngày');
    final long = _compute(stats: _stats(streakLongest: 30));
    expect(_badge(long, 'streak-30').earned, isTrue);
    expect(_badge(long, 'streak-7').progressLabel, '7/7 ngày');
  });

  test('ranh giới: 2 ngày liên tiếp chưa đạt Lửa nhỏ, 3 ngày đạt', () {
    expect(
      _badge(_compute(stats: _stats(streakLongest: 2)), 'streak-3').earned,
      isFalse,
    );
    expect(
      _badge(_compute(stats: _stats(streakLongest: 3)), 'streak-3').earned,
      isTrue,
    );
  });

  test('dishes-10 / dishes-25 theo số món khác nhau', () {
    final nine = _compute(stats: _stats(dishes: 9));
    expect(_badge(nine, 'dishes-10').earned, isFalse);
    expect(_badge(nine, 'dishes-10').progressLabel, '9/10 món');
    final ten = _compute(stats: _stats(dishes: 10));
    expect(_badge(ten, 'dishes-10').earned, isTrue);
    expect(_badge(ten, 'dishes-25').earned, isFalse);
    expect(
      _badge(_compute(stats: _stats(dishes: 25)), 'dishes-25').earned,
      isTrue,
    );
  });

  test('level-1/2/3: xong 100% kỹ năng của cấp; tiến độ kỹ năng', () {
    final all = _compute(
      levels: {
        'level-1': const LevelProgress(7, 7),
        'level-2': const LevelProgress(4, 7),
        'level-3': const LevelProgress(0, 3),
      },
    );
    expect(_badge(all, 'level-1').earned, isTrue);
    expect(_badge(all, 'level-2').earned, isFalse);
    expect(_badge(all, 'level-2').progressLabel, '4/7 kỹ năng');
    expect(_badge(all, 'level-3').earned, isFalse);
  });

  test('cấp không tồn tại hoặc rỗng không bao giờ đạt', () {
    final all = _compute(levels: {'level-1': const LevelProgress(0, 0)});
    expect(_badge(all, 'level-1').earned, isFalse);
    expect(_badge(all, 'level-3').earned, isFalse);
    expect(_badge(all, 'level-3').progressLabel, '0/1 kỹ năng');
  });

  test('journal-10 và planner theo ngưỡng 10', () {
    final under = _compute(notes: 9, planWeek: 9);
    expect(_badge(under, 'journal-10').earned, isFalse);
    expect(_badge(under, 'journal-10').progressLabel, '9/10 nhật ký');
    expect(_badge(under, 'planner').earned, isFalse);
    final over = _compute(notes: 14, planWeek: 21);
    expect(_badge(over, 'journal-10').earned, isTrue);
    expect(_badge(over, 'journal-10').progressLabel, '10/10 nhật ký');
    expect(_badge(over, 'planner').earned, isTrue);
  });

  group('maxPlanEntriesInWeek', () {
    test('đếm tuần (T2–CN) nhiều ô nhất', () {
      expect(
        maxPlanEntriesInWeek([
          '2026-11-30', '2026-12-01', '2026-12-01', '2026-12-06', // tuần 30/11
          '2026-12-07', // tuần sau
        ]),
        4,
      );
    });

    test('hai tuần khác nhau không cộng dồn; CN thuộc tuần trước', () {
      expect(
        maxPlanEntriesInWeek(['2026-12-06', '2026-12-06', '2026-12-07']),
        2,
      );
    });

    test('rỗng, ngày sai định dạng bị bỏ qua', () {
      expect(maxPlanEntriesInWeek([]), 0);
      expect(maxPlanEntriesInWeek(['abc', '2026-02-30', '']), 0);
    });

    test('tuần cắt ngang năm', () {
      expect(
        maxPlanEntriesInWeek(['2026-12-31', '2027-01-01', '2027-01-03']),
        3,
      );
    });
  });
}
