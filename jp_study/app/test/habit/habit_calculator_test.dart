import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/habit/habit_calculator.dart';

DateTime d(int day) => DateTime.utc(2026, 11, day);

void main() {
  group('dayKey / parseDayKey', () {
    test('định dạng YYYY-MM-DD có đệm 0, parse ngược đúng', () {
      expect(dayKey(DateTime.utc(2026, 1, 5)), '2026-01-05');
      expect(parseDayKey('2026-01-05'), DateTime.utc(2026, 1, 5));
      expect(parseDayKey('2026-1-5'), isNull);
      expect(parseDayKey('rác'), isNull);
    });
  });

  group('goalDays', () {
    test('ngày đạt khi số lượt >= mục tiêu', () {
      expect(goalDays({d(1): 30, d(2): 29, d(3): 45}, 30), {d(1), d(3)});
    });

    test('mục tiêu 0 hoặc rỗng → không có ngày đạt', () {
      expect(goalDays({d(1): 5}, 0), isEmpty);
      expect(goalDays({}, 15), isEmpty);
    });
  });

  group('daysToFreeze', () {
    test('lỡ 1 ngày, có băng → chọn đúng ngày đó', () {
      expect(daysToFreeze(keepDays: {d(9), d(10)}, today: d(12), freezesAvailable: 1), [d(11)]);
    });

    test('lỡ 1 ngày, không băng → không chọn gì', () {
      expect(daysToFreeze(keepDays: {d(10)}, today: d(12), freezesAvailable: 0), isEmpty);
    });

    test('lỡ 2 ngày, chỉ 1 băng → không tiêu băng nào (chuỗi đứt dù sao, giữ băng)', () {
      expect(daysToFreeze(keepDays: {d(10)}, today: d(13), freezesAvailable: 1), isEmpty);
    });

    test('lỡ đúng bằng số băng → dùng hết', () {
      expect(daysToFreeze(keepDays: {d(8)}, today: d(12), freezesAvailable: 3), [d(9), d(10), d(11)]);
    });

    test('nghỉ rất lâu (chuỗi cũ từ nhiều tuần trước) → không đốt băng', () {
      expect(daysToFreeze(keepDays: {DateTime.utc(2026, 10, 1)}, today: d(12), freezesAvailable: 3), isEmpty);
    });

    test('lỡ 2 ngày, 3 băng → cả 2 ngày (không dùng thừa)', () {
      expect(daysToFreeze(keepDays: {d(10)}, today: d(13), freezesAvailable: 3), [d(11), d(12)]);
    });

    test('hôm qua đã giữ chuỗi → không lỡ gì', () {
      expect(daysToFreeze(keepDays: {d(11)}, today: d(12), freezesAvailable: 2), isEmpty);
    });

    test('hôm nay chưa đạt không bị coi là lỡ; ngày hôm nay/tương lai trong keepDays không làm mốc', () {
      expect(daysToFreeze(keepDays: {d(12), d(13)}, today: d(12), freezesAvailable: 2), isEmpty);
    });

    test('chưa từng có chuỗi → không dùng băng', () {
      expect(daysToFreeze(keepDays: {}, today: d(12), freezesAvailable: 3), isEmpty);
    });

    test('áp dụng kết quả rồi chạy lại → không chọn thêm (idempotent)', () {
      final keep = {d(10)};
      final first = daysToFreeze(keepDays: keep, today: d(12), freezesAvailable: 2);
      expect(first, [d(11)]);
      keep.addAll(first);
      expect(daysToFreeze(keepDays: keep, today: d(12), freezesAvailable: 1), isEmpty);
    });
  });

  group('lịch sử mục tiêu', () {
    test('encode/decode khứ hồi, bỏ mục sai dạng, sắp theo ngày', () {
      final h = decodeGoalHistory('2026-11-20:60,rác,1970-01-01:30,2026-11-21:0');
      expect(h, [(from: DateTime.utc(1970), goal: 30), (from: d(20), goal: 60)]);
      expect(decodeGoalHistory(encodeGoalHistory(h)), h);
      expect(decodeGoalHistory(null), isEmpty);
    });

    test('đổi lần đầu thêm mốc gốc; đổi lại trong ngày chỉ giữ lần cuối; trùng mục tiêu cũ thì gộp', () {
      var h = withGoalChange(const [], today: d(20), oldGoal: 15, newGoal: 60);
      expect(h, [(from: DateTime.utc(1970), goal: 15), (from: d(20), goal: 60)]);
      h = withGoalChange(h, today: d(20), oldGoal: 60, newGoal: 30);
      expect(h, [(from: DateTime.utc(1970), goal: 15), (from: d(20), goal: 30)]);
      h = withGoalChange(h, today: d(20), oldGoal: 30, newGoal: 15);
      expect(h, [(from: DateTime.utc(1970), goal: 15)]);
    });

    test('goalOn lấy mốc gần nhất <= ngày', () {
      final h = [(from: DateTime.utc(1970), goal: 15), (from: d(20), goal: 60)];
      expect(goalOn(d(19), h, 30), 15);
      expect(goalOn(d(20), h, 30), 60);
      expect(goalOn(d(25), h, 30), 60);
      expect(goalOn(d(1), const [], 30), 30);
    });

    test('nâng mục tiêu không làm ngày cũ mất "đạt"; hôm nay dùng mục tiêu hiện tại', () {
      final h = [(from: DateTime.utc(1970), goal: 15), (from: d(12), goal: 60)];
      final days = goalDaysWithHistory({d(10): 15, d(11): 20, d(12): 30}, history: h, currentGoal: 60, today: d(12));
      expect(days, {d(10), d(11)});
    });
  });

  group('shouldAwardFreeze', () {
    bool award({bool achieved = true, int streak = 7, String? last, int freezes = 0, int day = 7}) => shouldAwardFreeze(
      todayAchieved: achieved,
      currentStreak: streak,
      lastAwardDay: last,
      today: d(day),
      freezes: freezes,
    );

    test('mốc 7, 14, 21 được tặng', () {
      expect(award(streak: 7), isTrue);
      expect(award(streak: 14), isTrue);
      expect(award(streak: 21), isTrue);
    });

    test('không phải bội của 7 / chuỗi 0 → không tặng', () {
      expect(award(streak: 6), isFalse);
      expect(award(streak: 8), isFalse);
      expect(award(streak: 0), isFalse);
    });

    test('hôm nay chưa đạt mục tiêu → không tặng', () => expect(award(achieved: false), isFalse));

    test('đã tặng hôm nay → không tặng lần 2', () => expect(award(last: '2026-11-07'), isFalse));

    test('đã tặng ngày khác vẫn được tặng', () => expect(award(last: '2026-11-01'), isTrue));

    test('trần $maxStreakFreezes băng', () {
      expect(award(freezes: 2), isTrue);
      expect(award(freezes: 3), isFalse);
    });
  });

  group('greetingForHour', () {
    test('theo buổi', () {
      expect(greetingForHour(5), 'Chào buổi sáng');
      expect(greetingForHour(10), 'Chào buổi sáng');
      expect(greetingForHour(12), 'Chào buổi trưa');
      expect(greetingForHour(15), 'Chào buổi chiều');
      expect(greetingForHour(20), 'Chào buổi tối');
      expect(greetingForHour(2), 'Chào buổi tối');
    });
  });
}
