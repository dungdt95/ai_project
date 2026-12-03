import 'package:cooking_app/core/utils/daily_reminder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('nextDailyOccurrence', () {
    test('giờ nhắc còn ở phía trước hôm nay', () {
      expect(
        nextDailyOccurrence(DateTime(2026, 12, 3, 9, 30), 17 * 60),
        DateTime(2026, 12, 3, 17),
      );
    });

    test('đã qua giờ nhắc hoặc đúng giờ → ngày mai', () {
      expect(
        nextDailyOccurrence(DateTime(2026, 12, 3, 18), 17 * 60),
        DateTime(2026, 12, 4, 17),
      );
      expect(
        nextDailyOccurrence(DateTime(2026, 12, 3, 17), 17 * 60),
        DateTime(2026, 12, 4, 17),
      );
    });

    test('qua cuối tháng/năm, nửa đêm, phút lẻ', () {
      expect(
        nextDailyOccurrence(DateTime(2026, 12, 31, 23, 59), 17 * 60),
        DateTime(2027, 1, 1, 17),
      );
      expect(
        nextDailyOccurrence(DateTime(2026, 12, 3, 0, 0), 0),
        DateTime(2026, 12, 4, 0, 0),
      );
      expect(
        nextDailyOccurrence(DateTime(2026, 12, 3, 6, 0), 6 * 60 + 45),
        DateTime(2026, 12, 3, 6, 45),
      );
    });

    test('giờ ngoài khoảng bị kẹp', () {
      expect(
        nextDailyOccurrence(DateTime(2026, 12, 3, 1), 99999),
        DateTime(2026, 12, 3, 23, 59),
      );
      expect(clampReminderMinutes(-5), 0);
    });
  });

  group('buildReminderMessage', () {
    test('có thực đơn → "Hôm nay thực đơn có: …"', () {
      final m = buildReminderMessage(
        menuTitles: ['Cá kho tộ', 'Canh chua'],
        streak: 5,
      );
      expect(m.body, 'Hôm nay thực đơn có: Cá kho tộ, Canh chua.');
    });

    test('nhiều hơn 3 món thì rút gọn', () {
      final m = buildReminderMessage(
        menuTitles: ['A', 'B', 'C', 'D', 'E'],
        streak: 0,
      );
      expect(m.body, 'Hôm nay thực đơn có: A, B, C và 2 món nữa.');
    });

    test('không có thực đơn, có streak → giữ chuỗi', () {
      final m = buildReminderMessage(menuTitles: [], streak: 3);
      expect(m.body, 'Giữ chuỗi 🔥 3 ngày — hôm nay nấu gì?');
    });

    test('không thực đơn, không streak, tên rỗng bị bỏ qua', () {
      final m = buildReminderMessage(menuTitles: ['  ', ''], streak: 0);
      expect(m.body, contains('Hôm nay nấu gì?'));
      expect(m.body, isNot(contains('🔥')));
    });
  });

  group('streakAtReminder', () {
    final now = DateTime(2026, 12, 3, 10);

    test('nhắc trong hôm nay: giữ nguyên streak', () {
      expect(
        streakAtReminder(
          now: now,
          fireAt: DateTime(2026, 12, 3, 17),
          currentStreak: 4,
          cookedToday: false,
        ),
        4,
      );
    });

    test(
      'nhắc ngày mai, hôm nay đã nấu → giữ; chưa nấu → chuỗi sẽ đứt = 0',
      () {
        final tomorrow = DateTime(2026, 12, 4, 17);
        expect(
          streakAtReminder(
            now: now,
            fireAt: tomorrow,
            currentStreak: 4,
            cookedToday: true,
          ),
          4,
        );
        expect(
          streakAtReminder(
            now: now,
            fireAt: tomorrow,
            currentStreak: 4,
            cookedToday: false,
          ),
          0,
        );
      },
    );
  });

  test('formatReminderTime và id cố định 3001', () {
    expect(formatReminderTime(17 * 60), '17:00');
    expect(formatReminderTime(7 * 60 + 5), '07:05');
    expect(dailyReminderNotificationId, 3001);
    expect(defaultReminderMinutes, 1020);
  });
}
