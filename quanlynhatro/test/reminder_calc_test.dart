import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/utils/reminder_calc.dart';

void main() {
  group('nextMeterReminders / meterReminders', () {
    test('ngày nhắc tháng này chưa qua -> bắt đầu từ tháng này', () {
      final now = DateTime(2026, 12, 1, 8);
      final r = nextMeterReminders(now, day: 25, hour: 9, minute: 30);
      expect(r, [
        DateTime(2026, 12, 25, 9, 30),
        DateTime(2027, 1, 25, 9, 30),
        DateTime(2027, 2, 25, 9, 30),
      ]);
    });

    test('ngày nhắc tháng này đã qua -> sang tháng sau (qua năm)', () {
      final now = DateTime(2026, 12, 26, 8);
      final r = nextMeterReminders(now, day: 25, hour: 9, minute: 0);
      expect(r.first, DateTime(2027, 1, 25, 9));
      expect(r.length, 3);
    });

    test('cùng ngày nhưng giờ đã qua -> tháng sau; chưa qua -> hôm nay', () {
      expect(
          nextMeterReminders(DateTime(2026, 5, 25, 10),
                  day: 25, hour: 9, minute: 0)
              .first,
          DateTime(2026, 6, 25, 9));
      expect(
          nextMeterReminders(DateTime(2026, 5, 25, 8),
                  day: 25, hour: 9, minute: 0)
              .first,
          DateTime(2026, 5, 25, 9));
    });

    test('ngày 29-31: tháng ngắn lùi về ngày cuối tháng', () {
      final now = DateTime(2027, 1, 31, 10); // sau 9:00 ngày 31/1
      final r = nextMeterReminders(now, day: 31, hour: 9, minute: 0);
      expect(r[0], DateTime(2027, 2, 28, 9)); // 2027 không nhuận
      expect(r[1], DateTime(2027, 3, 31, 9));
      expect(r[2], DateTime(2027, 4, 30, 9));
      expect(meterReminderInMonth(2028, 2, 30, 9, 0), DateTime(2028, 2, 29, 9));
    });

    test('meterReminders: ID liên tiếp, nội dung tiếng Việt', () {
      final r = meterReminders(DateTime(2026, 12, 1),
          day: 25, hour: 9, minute: 0);
      expect(r.map((e) => e.id), [1, 2, 3]);
      expect(r.first.title, 'Chốt số điện nước');
      expect(r.first.body, contains('12/2026'));
    });
  });

  group('contractReminders', () {
    final now = DateTime(2026, 12, 1, 8);
    ContractInfo c(int id, DateTime end) => ContractInfo(
        tenantId: id, roomNumber: '20$id', tenantName: 'Khách $id', contractEnd: end);

    test('đủ 2 mốc 15 và 7 ngày lúc 9:00', () {
      final r = contractReminders([c(1, DateTime(2026, 12, 31))], now);
      expect(r.length, 2);
      expect(r[0].when, DateTime(2026, 12, 16, 9));
      expect(r[1].when, DateTime(2026, 12, 24, 9));
      expect(r[0].body, contains('Phòng 201'));
      expect(r[0].body, contains('31/12/2026'));
      expect(r[0].body, contains('15 ngày'));
      expect(r[1].body, contains('7 ngày'));
    });

    test('mốc đã qua bị bỏ; hết hạn đã qua -> không nhắc', () {
      // Hết hạn sau 10 ngày: mốc 15 ngày đã qua, còn mốc 7 ngày.
      final r = contractReminders([c(1, DateTime(2026, 12, 11))], now);
      expect(r.length, 1);
      expect(r.single.when, DateTime(2026, 12, 4, 9));
      expect(contractReminders([c(2, DateTime(2026, 11, 20))], now), isEmpty);
    });

    test('ID duy nhất theo khách + mốc, không đụng dải khác', () {
      final r = contractReminders(
          [c(1, DateTime(2027, 3, 1)), c(2, DateTime(2027, 3, 1))], now);
      final ids = r.map((e) => e.id).toSet();
      expect(ids.length, 4);
      expect(ids.every((i) => i >= kReminderIdContractBase), isTrue);
    });

    test('sắp xếp theo thời gian', () {
      final r = contractReminders([
        c(1, DateTime(2027, 3, 1)),
        c(2, DateTime(2027, 1, 1)),
      ], now);
      for (var i = 1; i < r.length; i++) {
        expect(r[i].when.isBefore(r[i - 1].when), isFalse);
      }
    });
  });

  group('backup', () {
    test('isBackupOverdue: đúng ngưỡng 30 ngày; null = không nhắc', () {
      final now = DateTime(2026, 12, 1);
      expect(isBackupOverdue(null, now), isFalse);
      expect(isBackupOverdue(DateTime(2026, 11, 2), now), isFalse); // 29 ngày
      expect(isBackupOverdue(DateTime(2026, 11, 1), now), isTrue); // 30 ngày
    });

    test('chưa quá hạn -> nhắc đúng ngày hạn 9:00, nhắc lại sau 7 ngày', () {
      final r = backupReminders(
          DateTime(2026, 11, 20, 15), DateTime(2026, 12, 1, 8));
      expect(r[0].when, DateTime(2026, 12, 20, 9));
      expect(r[1].when, DateTime(2026, 12, 27, 9));
      expect(r[0].id, kReminderIdBackupBase);
    });

    test('đã quá hạn -> 9:00 kế tiếp (sau now ít nhất 1 giờ)', () {
      // 7:30 sáng: 9:00 hôm nay còn cách 1h30 -> hôm nay 9:00
      var r = backupReminders(
          DateTime(2026, 10, 1), DateTime(2026, 12, 1, 7, 30));
      expect(r[0].when, DateTime(2026, 12, 1, 9));
      // 8:30: chưa đủ 1 giờ cách 9:00 -> ngày mai
      r = backupReminders(DateTime(2026, 10, 1), DateTime(2026, 12, 1, 8, 30));
      expect(r[0].when, DateTime(2026, 12, 2, 9));
      // 15:00 -> ngày mai
      r = backupReminders(DateTime(2026, 10, 1), DateTime(2026, 12, 1, 15));
      expect(r[0].when, DateTime(2026, 12, 2, 9));
    });

    test('chưa có mốc sao lưu -> không lên lịch', () {
      expect(backupReminders(null, DateTime(2026, 12, 1)), isEmpty);
    });
  });
}
