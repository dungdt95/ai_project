import 'package:cooking_app/core/utils/week_dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dateKey đệm số 0 và parseDateKey khứ hồi', () {
    expect(dateKey(DateTime(2026, 1, 5)), '2026-01-05');
    expect(parseDateKey('2026-01-05'), DateTime(2026, 1, 5));
  });

  test('parseDateKey từ chối chuỗi sai và ngày không tồn tại', () {
    expect(parseDateKey(null), isNull);
    expect(parseDateKey('5/1/2026'), isNull);
    expect(parseDateKey('2026-02-30'), isNull);
    expect(parseDateKey('2026-13-01'), isNull);
    expect(parseDateKey('2026-1-5'), isNull);
  });

  test('tuần bắt đầu Thứ 2: mọi ngày trong tuần về cùng một Thứ 2', () {
    // 2026-12-03 là Thứ 5.
    final monday = DateTime(2026, 11, 30);
    for (var i = 0; i < 7; i++) {
      expect(mondayOf(DateTime(2026, 11, 30 + i, 23, 59)), monday);
    }
    expect(mondayOf(DateTime(2026, 12, 3)), monday);
    expect(mondayOf(DateTime(2026, 12, 7)), DateTime(2026, 12, 7));
    expect(monday.weekday, DateTime.monday);
  });

  test('Chủ nhật thuộc tuần trước, không nhảy sang tuần sau', () {
    expect(mondayOf(DateTime(2026, 12, 6)), DateTime(2026, 11, 30));
  });

  test('tuần qua cuối tháng', () {
    final days = weekDays(mondayOf(DateTime(2026, 12, 3)));
    expect(days.map(dateKey), [
      '2026-11-30',
      '2026-12-01',
      '2026-12-02',
      '2026-12-03',
      '2026-12-04',
      '2026-12-05',
      '2026-12-06',
    ]);
  });

  test('tuần qua cuối năm (và năm nhuận)', () {
    final days = weekDays(mondayOf(DateTime(2027, 1, 1)));
    expect(days.first, DateTime(2026, 12, 28));
    expect(days.map(dateKey), contains('2026-12-31'));
    expect(days.last, DateTime(2027, 1, 3));
    expect(dateKey(addDays(DateTime(2028, 2, 28), 1)), '2028-02-29');
    expect(dateKey(addDays(DateTime(2027, 2, 28), 1)), '2027-03-01');
  });

  test('addDays đi lùi qua đầu năm; chuyển tuần ±1 đúng 7 ngày', () {
    expect(dateKey(addDays(DateTime(2027, 1, 3), -7)), '2026-12-27');
    final m = DateTime(2026, 12, 28);
    expect(dateKey(addDays(m, 7)), '2027-01-04');
    expect(addDays(m, 7).weekday, DateTime.monday);
  });

  test('nhãn thứ', () {
    expect(weekdayLabel(DateTime(2026, 12, 7)), 'Thứ 2');
    expect(weekdayLabel(DateTime(2026, 12, 6)), 'Chủ nhật');
    expect(shortDate(DateTime(2026, 12, 3)), '3/12');
  });
}
