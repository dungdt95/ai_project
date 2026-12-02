import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/core/utils/date_utils.dart';

void main() {
  group('addMonths', () {
    test('31/1 + 1 tháng = 28/2 (năm thường)', () {
      expect(addMonths(DateTime(2027, 1, 31), 1), DateTime(2027, 2, 28));
    });
    test('31/1 + 1 tháng = 29/2 (năm nhuận)', () {
      expect(addMonths(DateTime(2028, 1, 31), 1), DateTime(2028, 2, 29));
    });
    test('qua năm', () {
      expect(addMonths(DateTime(2026, 11, 15), 3), DateTime(2027, 2, 15));
      expect(addMonths(DateTime(2026, 12, 31), 12), DateTime(2027, 12, 31));
    });
    test('30/11 + 3 tháng = 28/2', () {
      expect(addMonths(DateTime(2026, 11, 30), 3), DateTime(2027, 2, 28));
    });
  });

  group('monthsBetween', () {
    test('tháng tròn', () {
      expect(monthsBetween(DateTime(2026, 1, 15), DateTime(2026, 7, 15)), 6);
    });
    test('chưa đủ tháng thì không làm tròn lên', () {
      expect(monthsBetween(DateTime(2026, 1, 15), DateTime(2026, 7, 14)), 5);
    });
    test('31/1 → 28/2 là 1 tháng', () {
      expect(monthsBetween(DateTime(2027, 1, 31), DateTime(2027, 2, 28)), 1);
    });
    test('ngày đáo hạn trước ngày gửi → 0', () {
      expect(monthsBetween(DateTime(2026, 5, 1), DateTime(2026, 4, 1)), 0);
    });
    test('đối xứng với addMonths', () {
      for (final n in [1, 2, 3, 6, 9, 12, 18, 24, 36]) {
        final start = DateTime(2026, 8, 31);
        expect(monthsBetween(start, addMonths(start, n)), n);
      }
    });
  });

  test('reminderDateTime: 08:00 sáng, trước hạn đúng số ngày (qua tháng)', () {
    expect(reminderDateTime(DateTime(2026, 3, 2), 3), DateTime(2026, 2, 27, 8));
    expect(reminderDateTime(DateTime(2026, 1, 1), 1), DateTime(2025, 12, 31, 8));
  });
}
