import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/core/utils/recurrence.dart';

void main() {
  const monthly = RecurrenceFrequency.monthly;
  const weekly = RecurrenceFrequency.weekly;

  group('nextOccurrence monthly', () {
    test('ngày 31 kẹp về cuối tháng rồi trở lại 31, không trôi', () {
      var d = DateTime(2026, 1, 31);
      d = nextOccurrence(d, monthly, 31);
      expect(d, DateTime(2026, 2, 28));
      d = nextOccurrence(d, monthly, 31);
      expect(d, DateTime(2026, 3, 31));
      d = nextOccurrence(d, monthly, 31);
      expect(d, DateTime(2026, 4, 30));
      d = nextOccurrence(d, monthly, 31);
      expect(d, DateTime(2026, 5, 31));
    });

    test('năm nhuận: 31 → 29/2', () {
      expect(nextOccurrence(DateTime(2028, 1, 31), monthly, 31), DateTime(2028, 2, 29));
      expect(nextOccurrence(DateTime(2028, 2, 29), monthly, 31), DateTime(2028, 3, 31));
    });

    test('ngày 30 trong tháng 2', () {
      expect(nextOccurrence(DateTime(2026, 1, 30), monthly, 30), DateTime(2026, 2, 28));
    });

    test('trong cùng tháng nếu ngày đích còn ở phía sau', () {
      expect(nextOccurrence(DateTime(2026, 5, 3), monthly, 15), DateTime(2026, 5, 15));
    });

    test('qua năm', () {
      expect(nextOccurrence(DateTime(2026, 12, 15), monthly, 15), DateTime(2027, 1, 15));
    });

    test('bỏ qua phần giờ của mốc', () {
      expect(nextOccurrence(DateTime(2026, 5, 15, 23, 59), monthly, 15), DateTime(2026, 6, 15));
    });
  });

  group('nextOccurrence weekly (Thứ 2 = 1)', () {
    test('2026-05-20 là Thứ 4', () {
      expect(DateTime(2026, 5, 20).weekday, DateTime.wednesday);
      expect(nextOccurrence(DateTime(2026, 5, 20), weekly, 1), DateTime(2026, 5, 25));
      expect(nextOccurrence(DateTime(2026, 5, 20), weekly, 5), DateTime(2026, 5, 22));
      expect(nextOccurrence(DateTime(2026, 5, 20), weekly, 7), DateTime(2026, 5, 24));
    });

    test('đúng thứ đó thì lấy tuần sau', () {
      expect(nextOccurrence(DateTime(2026, 5, 25), weekly, 1), DateTime(2026, 6, 1));
    });
  });

  group('firstOccurrence', () {
    test('gồm cả ngày bắt đầu nếu đúng lịch', () {
      expect(firstOccurrence(DateTime(2026, 5, 15), monthly, 15), DateTime(2026, 5, 15));
      expect(firstOccurrence(DateTime(2026, 5, 25), weekly, 1), DateTime(2026, 5, 25));
    });

    test('ngày bắt đầu sau ngày đích thì sang tháng sau', () {
      expect(firstOccurrence(DateTime(2026, 5, 16), monthly, 15), DateTime(2026, 6, 15));
      expect(firstOccurrence(DateTime(2026, 2, 1), monthly, 31), DateTime(2026, 2, 28));
    });
  });
}
