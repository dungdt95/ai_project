import 'package:cooking_app/core/utils/grocery_category.dart';
import 'package:cooking_app/core/utils/pantry_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 3, 10, 30);
  int day(int offset) => expiryMsFromDays(offset, now);

  group('expiryStatus / daysUntilExpiry', () {
    test('không rõ hạn', () {
      expect(expiryStatus(null, now), ExpiryStatus.unknown);
      expect(daysUntilExpiry(null, now), isNull);
    });
    test('hết hạn khi ngày hạn đã qua', () {
      expect(expiryStatus(day(-1), now), ExpiryStatus.expired);
      expect(expiryStatus(day(-10), now), ExpiryStatus.expired);
    });
    test('hôm nay và ≤ 2 ngày là sắp hết hạn', () {
      expect(expiryStatus(day(0), now), ExpiryStatus.soon);
      expect(expiryStatus(day(1), now), ExpiryStatus.soon);
      expect(expiryStatus(day(2), now), ExpiryStatus.soon);
    });
    test('≥ 3 ngày là bình thường', () {
      expect(expiryStatus(day(3), now), ExpiryStatus.ok);
      expect(expiryStatus(day(30), now), ExpiryStatus.ok);
    });
    test('qua nửa đêm vẫn tính theo ngày lịch', () {
      final lateNight = DateTime(2026, 12, 3, 23, 59);
      expect(daysUntilExpiry(day(0), lateNight), 0);
      expect(daysUntilExpiry(day(1), lateNight), 1);
    });
  });

  test('hạn mặc định theo nhóm', () {
    expect(defaultExpiryDays(GroceryCategory.thitCa), 2);
    expect(defaultExpiryDays(GroceryCategory.rauCu), 4);
    expect(defaultExpiryDays(GroceryCategory.suaDongLanh), 5);
    expect(defaultExpiryDays(GroceryCategory.kho), isNull);
    expect(defaultExpiryDays(GroceryCategory.khac), isNull);
  });

  group('expiryNotificationTime', () {
    test('08:00 ngày trước hạn', () {
      final at = expiryNotificationTime(day(3), now);
      expect(at, DateTime(2026, 12, 5, 8));
    });
    test('hạn ngày mai: mốc 08:00 hôm nay còn tương lai khi đang 07:00', () {
      final early = DateTime(2026, 12, 3, 7);
      expect(expiryNotificationTime(day(1), early), DateTime(2026, 12, 3, 8));
    });
    test('mốc đã qua (dù món chưa hết hạn) -> không đặt', () {
      expect(
        expiryNotificationTime(day(1), now),
        isNull,
      ); // 08:00 hôm nay < 10:30
      expect(expiryNotificationTime(day(0), now), isNull);
    });
    test('đúng 08:00 (không còn ở tương lai) -> không đặt', () {
      final exact = DateTime(2026, 12, 3, 8);
      expect(expiryNotificationTime(day(1), exact), isNull);
    });
    test('đã hết hạn hoặc không rõ hạn -> không đặt', () {
      expect(expiryNotificationTime(day(-2), now), isNull);
      expect(expiryNotificationTime(null, now), isNull);
    });
    test('qua ranh giới tháng', () {
      final dec31 = DateTime(2026, 12, 20);
      final exp = expiryMsFromDate(DateTime(2027, 1, 1));
      expect(expiryNotificationTime(exp, dec31), DateTime(2026, 12, 31, 8));
    });
  });

  test('expiryLabel', () {
    expect(expiryLabel(null, now), isNull);
    expect(expiryLabel(day(-1), now), 'Hết hạn hôm qua');
    expect(expiryLabel(day(-3), now), 'Hết hạn 3 ngày trước');
    expect(expiryLabel(day(0), now), 'Hạn dùng hôm nay');
    expect(expiryLabel(day(1), now), 'Còn 1 ngày');
    expect(expiryLabel(day(5), now), 'Còn 5 ngày');
  });

  test('dải id thông báo hạn dùng tách khỏi timer (1001–1999)', () {
    expect(pantryNotificationIdBase + 1, 2001);
  });
}
