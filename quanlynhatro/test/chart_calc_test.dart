import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/models/expense.dart';
import 'package:quanlynhatro/models/payment.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/utils/chart_calc.dart';

void main() {
  group('monthsEnding', () {
    test('6 tháng, cũ nhất trước, qua ranh giới năm', () {
      final m = monthsEnding(2, 2027);
      expect(m.map((e) => '${e.month}/${e.year}').toList(),
          ['9/2026', '10/2026', '11/2026', '12/2026', '1/2027', '2/2027']);
    });
    test('count tùy chọn', () {
      expect(monthsEnding(11, 2026, count: 1).single, (month: 11, year: 2026));
    });
  });

  group('buildMonthlyFinance', () {
    Payment pay(int amount, DateTime d) =>
        Payment(invoiceId: 1, amount: amount, paidAt: d);
    Expense exp(int amount, int m, int y) => Expense(
        locationId: 1,
        month: m,
        year: y,
        category: ExpenseCategory.other,
        title: 't',
        amount: amount);

    test('gom thu theo paid_at, chi theo tháng/năm của khoản chi', () {
      final r = buildMonthlyFinance(
        endMonth: 11,
        endYear: 2026,
        payments: [
          pay(1000, DateTime(2026, 11, 5)),
          pay(500, DateTime(2026, 11, 30, 23, 59)),
          pay(700, DateTime(2026, 10, 1)),
          pay(9999, DateTime(2026, 4, 30)), // ngoài 6 tháng
          pay(8888, DateTime(2025, 11, 5)), // cùng tháng khác năm
        ],
        expenses: [
          exp(300, 11, 2026),
          exp(200, 9, 2026),
          exp(5, 11, 2025),
        ],
      );
      expect(r.length, 6);
      expect(r.first.month, 6);
      expect(r.last.month, 11);
      expect(r.last.collected, 1500);
      expect(r.last.expense, 300);
      expect(r.last.profit, 1200);
      expect(r[4].collected, 700); // tháng 10
      expect(r[4].profit, 700);
      expect(r[3].expense, 200); // tháng 9
      expect(r[3].profit, -200);
      expect(r[0].collected, 0); // tháng 6 trống
    });

    test('không có dữ liệu -> 6 điểm 0', () {
      final r = buildMonthlyFinance(
          endMonth: 1, endYear: 2026, payments: [], expenses: []);
      expect(r.length, 6);
      expect(r.every((e) => e.collected == 0 && e.expense == 0), isTrue);
    });
  });

  group('occupancy', () {
    final rooms = [
      Room(id: 1, locationId: 1, roomNumber: '101', baseRent: 1),
      Room(id: 2, locationId: 1, roomNumber: '102', baseRent: 1),
      Room(id: 3, locationId: 2, roomNumber: '201', baseRent: 1),
      Room(id: 4, locationId: 2, roomNumber: '202', baseRent: 1),
      Room(id: 5, locationId: 2, roomNumber: '203', baseRent: 1),
    ];

    test('toàn hệ thống', () {
      final o = calcOccupancy(rooms, {1, 3, 4});
      expect(o.occupied, 3);
      expect(o.total, 5);
      expect(o.percent, closeTo(60, 1e-9));
    });

    test('theo địa điểm', () {
      final m = occupancyByLocation(rooms, {1, 3, 4});
      expect(m[1]!.occupied, 1);
      expect(m[1]!.total, 2);
      expect(m[1]!.percent, 50);
      expect(m[2]!.occupied, 2);
      expect(m[2]!.total, 3);
    });

    test('khách của phòng không tồn tại không tính; 0 phòng -> 0%', () {
      expect(calcOccupancy(rooms, {99}).occupied, 0);
      expect(calcOccupancy([], {1}).percent, 0);
    });
  });

  group('formatCompactMoney', () {
    test('rút gọn', () {
      expect(formatCompactMoney(0), '0');
      expect(formatCompactMoney(850), '850');
      expect(formatCompactMoney(1000), '1k');
      expect(formatCompactMoney(450000), '450k');
      expect(formatCompactMoney(3200000), '3,2tr');
      expect(formatCompactMoney(3000000), '3tr');
      expect(formatCompactMoney(999999), '1tr');
      expect(formatCompactMoney(1500000000), '1,5 tỷ');
      expect(formatCompactMoney(-3200000), '-3,2tr');
    });
  });
}
