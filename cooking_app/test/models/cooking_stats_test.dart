import 'package:cooking_app/core/utils/money_format.dart';
import 'package:cooking_app/models/cooking_stats.dart';
import 'package:cooking_app/models/stats_settings.dart';
import 'package:flutter_test/flutter_test.dart';

CookLog _log(String id, DateTime at, {int servings = 4}) => CookLog(
  recipeId: id,
  cookedAtMs: at.millisecondsSinceEpoch,
  servings: servings,
);

CookingStats _stats(List<CookLog> logs, DateTime now) =>
    computeCookingStats(logs, now, const StatsSettings());

void main() {
  // 2026-12-03 là Thứ Năm.
  final now = DateTime(2026, 12, 3, 18);

  group('streak', () {
    test('không có log: mọi số liệu bằng 0', () {
      final s = _stats([], now);
      expect(s.currentStreak, 0);
      expect(s.longestStreak, 0);
      expect(s.cookedToday, isFalse);
      expect(s.totalCooks, 0);
      expect(s.conqueredDishes, 0);
      expect(s.newDishesThisMonth, 0);
      for (final r in StatsRange.values) {
        expect(s.period(r).cookCount, 0);
        expect(s.period(r).savingsVnd, 0);
      }
      expect(s.weeks, hasLength(8));
      expect(s.weeks.every((w) => w.count == 0), isTrue);
    });

    test('nấu hôm nay, hôm qua, hôm kia → 3', () {
      final s = _stats([
        _log('a', DateTime(2026, 12, 3, 7)),
        _log('b', DateTime(2026, 12, 2, 20)),
        _log('c', DateTime(2026, 12, 1, 12)),
      ], now);
      expect(s.currentStreak, 3);
      expect(s.longestStreak, 3);
      expect(s.cookedToday, isTrue);
    });

    test('chưa nấu hôm nay nhưng hôm qua có: streak vẫn giữ', () {
      final s = _stats([
        _log('a', DateTime(2026, 12, 2, 20)),
        _log('b', DateTime(2026, 12, 1, 20)),
      ], now);
      expect(s.currentStreak, 2);
      expect(s.cookedToday, isFalse);
    });

    test('lần nấu gần nhất là hôm kia: streak hiện tại đã đứt = 0', () {
      final s = _stats([
        _log('a', DateTime(2026, 12, 1, 20)),
        _log('b', DateTime(2026, 11, 30, 20)),
      ], now);
      expect(s.currentStreak, 0);
      expect(s.longestStreak, 2);
    });

    test('log trùng ngày chỉ tính 1 ngày nấu, nhưng vẫn tính số lần', () {
      final s = _stats([
        _log('a', DateTime(2026, 12, 3, 7)),
        _log('a', DateTime(2026, 12, 3, 12)),
        _log('b', DateTime(2026, 12, 3, 19)),
      ], now);
      expect(s.currentStreak, 1);
      expect(s.longestStreak, 1);
      expect(s.totalCooks, 3);
      expect(s.period(StatsRange.week).cookCount, 3);
    });

    test('nửa đêm: 23:59 hôm qua và 00:00 hôm nay là 2 ngày liên tiếp', () {
      final midnight = DateTime(2026, 12, 3, 0, 0, 30);
      final s = _stats([
        _log('a', DateTime(2026, 12, 2, 23, 59, 59)),
        _log('b', DateTime(2026, 12, 3, 0, 0, 1)),
      ], midnight);
      expect(s.currentStreak, 2);
      expect(s.cookedToday, isTrue);
    });

    test(
      'nửa đêm: log lúc 23:59:59 hôm qua, bây giờ 00:00:01 → vẫn giữ chuỗi',
      () {
        final s = _stats([
          _log('a', DateTime(2026, 12, 2, 23, 59, 59)),
        ], DateTime(2026, 12, 3, 0, 0, 1));
        expect(s.currentStreak, 1);
        expect(s.cookedToday, isFalse);
      },
    );

    test('chuỗi liên tiếp qua cuối tháng', () {
      final s = _stats([
        _log('a', DateTime(2026, 11, 29)),
        _log('a', DateTime(2026, 11, 30)),
        _log('a', DateTime(2026, 12, 1)),
        _log('a', DateTime(2026, 12, 2)),
      ], DateTime(2026, 12, 2, 10));
      expect(s.currentStreak, 4);
      expect(s.longestStreak, 4);
    });

    test('chuỗi liên tiếp qua cuối năm và năm nhuận', () {
      final s = _stats([
        _log('a', DateTime(2026, 12, 30)),
        _log('a', DateTime(2026, 12, 31)),
        _log('a', DateTime(2027, 1, 1)),
      ], DateTime(2027, 1, 1, 9));
      expect(s.currentStreak, 3);
      final leap = _stats([
        _log('a', DateTime(2028, 2, 28)),
        _log('a', DateTime(2028, 2, 29)),
      ], DateTime(2028, 3, 1, 9));
      expect(leap.currentStreak, 2);
    });

    test('chuỗi dài nhất nằm ở quá khứ, chuỗi hiện tại ngắn hơn', () {
      final s = _stats([
        for (var d = 1; d <= 5; d++) _log('a', DateTime(2026, 11, d)),
        _log('b', DateTime(2026, 12, 3)),
      ], now);
      expect(s.longestStreak, 5);
      expect(s.currentStreak, 1);
    });

    test('đổi giờ mùa hè không làm đứt chuỗi (ngày lịch, không phải 24h)', () {
      // Mốc đổi giờ điển hình của Bắc Mỹ/châu Âu; trên máy không có DST vẫn đúng.
      for (final days in [
        [DateTime(2026, 3, 7, 23), DateTime(2026, 3, 8, 1)],
        [DateTime(2026, 3, 28, 23, 30), DateTime(2026, 3, 29, 0, 30)],
        [DateTime(2026, 10, 24, 23, 30), DateTime(2026, 10, 25, 0, 30)],
        [DateTime(2026, 11, 1, 0, 30), DateTime(2026, 11, 2, 23, 30)],
      ]) {
        final s = _stats([
          _log('a', days[0]),
          _log('a', days[1]),
        ], DateTime(days[1].year, days[1].month, days[1].day, 12));
        expect(s.currentStreak, days[0].day == days[1].day ? 1 : 2);
      }
    });

    test('log ở tương lai không kéo dài streak hiện tại', () {
      final s = _stats([_log('a', DateTime(2026, 12, 6))], now);
      expect(s.currentStreak, 0);
    });
  });

  group('món đã chinh phục / món mới tháng này', () {
    test('đếm recipe_id khác nhau, kể cả món đã xoá khỏi thư viện', () {
      // Thống kê không tra thư viện nên món đã xoá vẫn được đếm.
      final s = _stats([
        _log('builtin-a', DateTime(2026, 12, 1)),
        _log('builtin-a', DateTime(2026, 12, 2)),
        _log('ai-da-xoa', DateTime(2026, 10, 2)),
        _log('user-b', DateTime(2026, 9, 2)),
      ], now);
      expect(s.conqueredDishes, 3);
    });

    test('món mới tháng này = lần nấu ĐẦU TIÊN rơi vào tháng hiện tại', () {
      final s = _stats([
        _log('cu', DateTime(2026, 11, 20)),
        _log(
          'cu',
          DateTime(2026, 12, 2),
        ), // nấu lại trong tháng: không phải mới
        _log('moi', DateTime(2026, 12, 1)),
        _log('moi2', DateTime(2026, 12, 3)),
      ], now);
      expect(s.newDishesThisMonth, 2);
    });

    test('ranh giới tháng: 00:00 ngày 1 và 23:59 ngày cuối tháng trước', () {
      final s = _stats([
        _log('a', DateTime(2026, 11, 30, 23, 59, 59)),
        _log('b', DateTime(2026, 12, 1, 0, 0, 0)),
      ], now);
      expect(s.newDishesThisMonth, 1);
    });

    test('đổi năm: tháng 1 không lẫn với tháng 1 năm trước', () {
      final s = _stats([
        _log('a', DateTime(2026, 1, 15)),
        _log('b', DateTime(2027, 1, 2)),
      ], DateTime(2027, 1, 10));
      expect(s.newDishesThisMonth, 1);
      expect(s.period(StatsRange.month).cookCount, 1);
    });
  });

  group('khoảng thời gian, số suất, tiết kiệm', () {
    test('tuần = Thứ 2 đến Chủ nhật hiện tại; tháng; toàn bộ', () {
      final s = _stats([
        _log('a', DateTime(2026, 11, 29, 23, 59), servings: 2), // CN tuần trước
        _log('a', DateTime(2026, 11, 30, 0, 0), servings: 3), // T2 tuần này
        _log('b', DateTime(2026, 12, 3), servings: 4),
        _log('c', DateTime(2026, 11, 10), servings: 5),
      ], now);
      final week = s.period(StatsRange.week);
      expect(week.cookCount, 2);
      expect(week.servings, 7);
      expect(week.distinctDishes, 2);
      final month = s.period(StatsRange.month);
      expect(month.cookCount, 1); // chỉ có log ngày 3/12 thuộc tháng 12
      final all = s.period(StatsRange.all);
      expect(all.cookCount, 4);
      expect(all.servings, 14);
    });

    test('tuần bắt đầu T2 kể cả khi đang là Chủ nhật', () {
      final sunday = DateTime(2026, 12, 6, 20);
      final s = _stats([
        _log('a', DateTime(2026, 11, 30)), // T2
        _log('b', DateTime(2026, 11, 29)), // CN tuần trước
      ], sunday);
      expect(s.period(StatsRange.week).cookCount, 1);
    });

    test('tiết kiệm = số suất × (giá ăn ngoài − tự nấu), mặc định 20.000', () {
      final s = _stats([
        _log('a', DateTime(2026, 12, 3), servings: 4),
        _log('b', DateTime(2026, 12, 2), servings: 3),
      ], now);
      expect(s.period(StatsRange.all).savingsVnd, 7 * 20000);
    });

    test('giá tự nấu cao hơn ăn ngoài: tiết kiệm 0, không âm', () {
      final s = computeCookingStats(
        [_log('a', DateTime(2026, 12, 3), servings: 4)],
        now,
        const StatsSettings(outsideMealPrice: 20000, homeMealPrice: 50000),
      );
      expect(s.period(StatsRange.all).savingsVnd, 0);
    });

    test('số suất âm/hỏng bị coi là 0', () {
      final s = _stats([
        _log('a', DateTime(2026, 12, 3), servings: -5),
        _log('b', DateTime(2026, 12, 3), servings: 0),
      ], now);
      expect(s.period(StatsRange.all).servings, 0);
    });
  });

  group('biểu đồ 8 tuần', () {
    test('8 cột, cũ → mới, cột cuối là tuần hiện tại, nhãn "T2 dd/MM"', () {
      final s = _stats([
        _log('a', DateTime(2026, 12, 3)),
        _log('a', DateTime(2026, 12, 1)),
        _log('b', DateTime(2026, 11, 29, 23, 59)), // CN tuần trước
        _log('c', DateTime(2026, 10, 12)), // T2 đúng 7 tuần trước
        _log(
          'd',
          DateTime(2026, 10, 11, 23, 59),
        ), // 8 tuần trước: ngoài biểu đồ
      ], now);
      expect(s.weeks, hasLength(8));
      expect(s.weeks.last.isCurrent, isTrue);
      expect(s.weeks.where((w) => w.isCurrent), hasLength(1));
      expect(s.weeks.last.count, 2);
      expect(s.weeks[6].count, 1);
      expect(s.weeks.first.count, 1);
      expect(s.weeks.last.label, 'T2 30/11');
      expect(s.weeks.first.label, 'T2 12/10');
      // Tổng trong biểu đồ không gồm log quá 8 tuần.
      expect(s.weeks.fold<int>(0, (a, w) => a + w.count), 4);
    });

    test('cột đổi năm có nhãn đúng', () {
      final s = _stats([_log('a', DateTime(2027, 1, 5))], DateTime(2027, 1, 6));
      expect(s.weeks.last.weekStart, DateTime(2027, 1, 4));
      expect(s.weeks[6].label, 'T2 28/12');
      expect(s.weeks.last.count, 1);
    });
  });

  group('StatsSettings & định dạng tiền', () {
    test('mặc định 40.000 / 20.000', () {
      const s = StatsSettings();
      expect(s.outsideMealPrice, 40000);
      expect(s.homeMealPrice, 20000);
      expect(s.savingPerServing, 20000);
    });

    test('fromJson: hỏng → mặc định; ngoài khoảng → kẹp 0–1.000.000', () {
      expect(StatsSettings.fromJson(null), const StatsSettings());
      expect(StatsSettings.fromJson('x'), const StatsSettings());
      expect(
        StatsSettings.fromJson({
          'outsideMealPrice': 'a',
          'homeMealPrice': null,
        }),
        const StatsSettings(),
      );
      final clamped = StatsSettings.fromJson({
        'outsideMealPrice': 5000000,
        'homeMealPrice': -10,
      });
      expect(clamped.outsideMealPrice, 1000000);
      expect(clamped.homeMealPrice, 0);
      final round = StatsSettings.fromJson(
        const StatsSettings(
          outsideMealPrice: 55000,
          homeMealPrice: 12000,
        ).toJson(),
      );
      expect(round.outsideMealPrice, 55000);
      expect(round.homeMealPrice, 12000);
    });

    test('copyWith kẹp giá trị', () {
      final s = const StatsSettings().copyWith(outsideMealPrice: 9999999);
      expect(s.outsideMealPrice, 1000000);
    });

    test('formatVnd', () {
      expect(formatVnd(1250000), '1.250.000 ₫');
      expect(formatVnd(0), '0 ₫');
      expect(formatVnd(999), '999 ₫');
      expect(formatVnd(1000), '1.000 ₫');
      expect(formatVnd(20000), '20.000 ₫');
      expect(formatVnd(1000000), '1.000.000 ₫');
      expect(formatVnd(-1500), '-1.500 ₫');
    });
  });
}
