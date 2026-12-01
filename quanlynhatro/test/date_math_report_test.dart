import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/models/payment.dart';
import 'package:quanlynhatro/utils/date_math.dart';
import 'package:quanlynhatro/utils/report_calc.dart';

Invoice _inv(
        {int rent = 1000000,
        int prevDebt = 0,
        int paid = 0,
        int? carriedTo,
        int month = 11}) =>
    Invoice(
      id: 1,
      roomId: 1,
      month: month,
      year: 2026,
      rentFee: rent,
      prevDebt: prevDebt,
      paidAmount: paid,
      debtCarriedTo: carriedTo,
    );

void main() {
  group('Invoice: amountDue / remaining / paymentStatus', () {
    test('chưa thu, thu 1 phần, đã thu, kết chuyển', () {
      expect(_inv().paymentStatus, PaymentStatus.unpaid);
      expect(_inv(paid: 400000).paymentStatus, PaymentStatus.partial);
      expect(_inv(paid: 1000000).paymentStatus, PaymentStatus.paid);
      expect(_inv(paid: 400000, carriedTo: 9).paymentStatus,
          PaymentStatus.carried);
    });
    test('nợ cũ cộng vào phải trả; remaining không âm', () {
      final i = _inv(prevDebt: 500000, paid: 700000);
      expect(i.amountDue, 1500000);
      expect(i.remaining, 800000);
      expect(_inv(paid: 2000000).remaining, 0); // thu dư
      expect(_inv().amountDue, 1000000);
    });
  });

  group('calcMonthReport', () {
    test('doanh thu không gồm nợ cũ; còn nợ bỏ HĐ đã kết chuyển', () {
      final invoices = [
        _inv(rent: 1000000, paid: 500000, carriedTo: 7), // tháng N đã carry
        _inv(rent: 2000000, prevDebt: 500000, paid: 1000000),
        _inv(rent: 3000000, paid: 3000000),
      ];
      final s = calcMonthReport(
          month: 11, year: 2026, invoices: invoices, payments: const []);
      expect(s.revenue, 6000000);
      // 0 (carried) + (2.5tr - 1tr) + 0
      expect(s.outstanding, 1500000);
    });
    test('thực thu chỉ cộng payments có paid_at trong tháng đang xem', () {
      final pays = [
        Payment(invoiceId: 1, amount: 100, paidAt: DateTime(2026, 11, 1)),
        Payment(invoiceId: 1, amount: 200, paidAt: DateTime(2026, 11, 30, 23)),
        Payment(invoiceId: 1, amount: 400, paidAt: DateTime(2026, 10, 31, 23)),
        Payment(invoiceId: 1, amount: 800, paidAt: DateTime(2026, 12, 1)),
        Payment(invoiceId: 1, amount: 1600, paidAt: DateTime(2025, 11, 5)),
      ];
      final s = calcMonthReport(
          month: 11, year: 2026, invoices: const [], payments: pays);
      expect(s.collected, 300);
    });
  });

  group('addMonthsSafe / extendedContractEnd', () {
    test('31/01 + 1 tháng = 28/02 (2026) hoặc 29/02 (2028 nhuận)', () {
      expect(addMonthsSafe(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      expect(addMonthsSafe(DateTime(2028, 1, 31), 1), DateTime(2028, 2, 29));
    });
    test('29-31 sang tháng 30 ngày, qua năm, +12 tháng', () {
      expect(addMonthsSafe(DateTime(2026, 8, 31), 1), DateTime(2026, 9, 30));
      expect(addMonthsSafe(DateTime(2026, 10, 31), 6), DateTime(2027, 4, 30));
      expect(addMonthsSafe(DateTime(2028, 2, 29), 12), DateTime(2029, 2, 28));
      expect(addMonthsSafe(DateTime(2026, 12, 15), 1), DateTime(2027, 1, 15));
    });
    test('gia hạn tính từ max(hết hạn, hôm nay)', () {
      final today = DateTime(2026, 12, 1, 15, 30);
      // chưa tới hạn -> nối tiếp ngày hết hạn
      expect(extendedContractEnd(DateTime(2026, 12, 20), 6, today),
          DateTime(2027, 6, 20));
      // đã quá hạn -> tính từ hôm nay
      expect(extendedContractEnd(DateTime(2026, 10, 5), 6, today),
          DateTime(2027, 6, 1));
      // chưa có ngày hết hạn -> từ hôm nay
      expect(extendedContractEnd(null, 12, today), DateTime(2027, 12, 1));
      // hết hạn đúng hôm nay -> từ hôm nay
      expect(extendedContractEnd(DateTime(2026, 12, 1), 6, today),
          DateTime(2027, 6, 1));
    });
  });
}
