import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/utils/checkout_calc.dart';

Invoice inv(int month, int rent,
        {int? id,
        int? tenantId = 1,
        int paid = 0,
        int prevDebt = 0,
        int? carried,
        int year = 2026}) =>
    Invoice(
        id: id,
        roomId: 1,
        tenantId: tenantId,
        month: month,
        year: year,
        rentFee: rent,
        prevDebt: prevDebt,
        debtCarriedTo: carried,
        paidAmount: paid);

void main() {
  group('prorateByDays', () {
    test('tỷ lệ ngày, làm tròn nghìn', () {
      // 3.000.000 × 10/31 = 967.741 -> 968.000
      expect(prorateByDays(3000000, 10, 31), 968000);
      // 3.000.000 × 10/30 = 1.000.000
      expect(prorateByDays(3000000, 10, 30), 1000000);
      // 2.500.000 × 15/30 = 1.250.000
      expect(prorateByDays(2500000, 15, 30), 1250000);
    });
    test('nửa nghìn làm tròn lên', () {
      // 1.000.000 × 1/2 ... dùng 1.001 × 500/1000 không phải nghìn: kiểm tra
      // 30.000 × 1/60 = 500 -> 1.000
      expect(prorateByDays(30000, 1, 60), 1000);
      expect(prorateByDays(29000, 1, 60), 0); // 483 -> 0
    });
    test('đủ tháng hoặc quá -> nguyên số; 0 ngày -> 0', () {
      expect(prorateByDays(3000000, 31, 31), 3000000);
      expect(prorateByDays(3000000, 40, 31), 3000000);
      expect(prorateByDays(3000000, 0, 31), 0);
      expect(prorateByDays(0, 10, 31), 0);
    });
  });

  group('ngày ở tháng cuối', () {
    test('số ngày của tháng', () {
      expect(daysInMonthOf(DateTime(2026, 2, 5)), 28);
      expect(daysInMonthOf(DateTime(2028, 2, 5)), 29);
      expect(daysInMonthOf(DateTime(2026, 12, 31)), 31);
    });
    test('từ ngày 1 đến ngày trả (tính cả hai đầu)', () {
      expect(suggestStayDays(DateTime(2026, 12, 10), null), 10);
      expect(suggestStayDays(DateTime(2026, 12, 10), DateTime(2025, 6, 1)), 10);
    });
    test('HĐ bắt đầu cùng tháng -> tính từ ngày bắt đầu', () {
      expect(
          suggestStayDays(DateTime(2026, 12, 20), DateTime(2026, 12, 5)), 16);
      expect(
          suggestStayDays(DateTime(2026, 12, 5), DateTime(2026, 12, 5)), 1);
    });
    test('không bao giờ < 1', () {
      expect(
          suggestStayDays(DateTime(2026, 12, 3), DateTime(2026, 12, 9)), 1);
    });
  });

  group('allocateInOrder', () {
    test('cũ nhất trước, tối đa bằng số còn thiếu', () {
      expect(allocateInOrder([500000, 1200000], 1000000), [500000, 500000]);
      expect(allocateInOrder([500000, 1200000], 5000000), [500000, 1200000]);
      expect(allocateInOrder([500000, 0, 300000], 600000),
          [500000, 0, 100000]);
      expect(allocateInOrder([100], 0), [0]);
      expect(allocateInOrder([], 100), isEmpty);
    });
  });

  group('oldDebtInvoices', () {
    test('chỉ HĐ còn nợ của khách, bỏ HĐ kết chuyển và HĐ tháng cuối', () {
      final list = [
        inv(9, 1000000, id: 1, paid: 1000000), // đã thu đủ
        inv(10, 1000000, id: 2, paid: 500000), // nợ 500k
        inv(11, 1000000, id: 3, carried: 4), // đã kết chuyển
        inv(12, 1000000, id: 4), // tháng cuối
        inv(8, 700000, id: 5, tenantId: 99), // của khách khác
        inv(7, 400000, id: 6, tenantId: null), // không gắn khách
      ];
      final olds = oldDebtInvoices(list,
          tenantId: 1, finalMonth: 12, finalYear: 2026);
      expect(olds.map((i) => i.id), [6, 2]); // cũ nhất trước
      expect(sumRemaining(olds), 900000);
    });
  });

  group('buildFinalInvoice', () {
    FinalInvoiceInput input({Invoice? existing, List<DeductionItem>? ded}) =>
        FinalInvoiceInput(
          roomId: 1,
          tenantId: 1,
          moveOut: DateTime(2026, 12, 10),
          rentFee: 968000,
          internetFee: 50000,
          elecOld: 100,
          elecNew: 140,
          elecUnitPrice: 3500,
          waterOld: 10,
          waterNew: 13,
          waterUnitPrice: 20000,
          deductions: ded ?? const [],
          existing: existing,
        );

    test('tạo mới: tháng/năm theo ngày trả, khấu trừ vào extraFee', () {
      final i = buildFinalInvoice(input(
          ded: const [DeductionItem('Vỡ cửa kính', 200000), DeductionItem('', 50000)]));
      expect(i.id, isNull);
      expect(i.month, 12);
      expect(i.year, 2026);
      expect(i.tenantId, 1);
      expect(i.extraFee, 250000);
      expect(i.extraFeeNote, contains('Vỡ cửa kính'));
      expect(i.notes, 'Quyết toán trả phòng 10/12/2026');
      // 968.000 + 50.000 + 40×3.500 + 3×20.000 + 250.000
      expect(i.total, 968000 + 50000 + 140000 + 60000 + 250000);
    });

    test('đã có HĐ tháng đó: giữ id, nợ kết chuyển, phụ phí cũ, payments', () {
      final ex = inv(12, 3000000, id: 77, paid: 1000000, prevDebt: 300000)
          .copyWith(extraFee: 10000, notes: 'ghi chú cũ');
      final i = buildFinalInvoice(
          input(existing: ex, ded: const [DeductionItem('Vệ sinh', 100000)]));
      expect(i.id, 77);
      expect(i.prevDebt, 300000);
      expect(i.paidAmount, 1000000);
      expect(i.rentFee, 968000);
      expect(i.extraFee, 110000);
      expect(i.notes, 'ghi chú cũ\nQuyết toán trả phòng 10/12/2026');
    });

    test('khấu trừ âm/0 bị bỏ qua', () {
      final i = buildFinalInvoice(
          input(ded: const [DeductionItem('x', 0), DeductionItem('y', -5)]));
      expect(i.extraFee, 0);
      expect(i.extraFeeNote, isNull);
    });
  });

  group('calcSettlement', () {
    test('cọc lớn hơn nợ -> hoàn lại khách', () {
      // HĐ cuối 1.200.000 (đã gồm khấu trừ 200.000), nợ cũ 500.000, cọc 3.000.000
      final fin = inv(12, 1000000).copyWith(extraFee: 200000);
      final s = calcSettlement(finalInvoice: fin, oldDebt: 500000, deposit: 3000000);
      expect(s.finalTotal, 1200000);
      expect(s.finalDue, 1200000);
      expect(s.totalOwed, 1700000);
      expect(s.depositUsed, 1700000);
      expect(s.refund, 1300000);
      expect(s.extraToPay, 0);
    });

    test('cọc nhỏ hơn nợ -> khách đóng thêm', () {
      final fin = inv(12, 2000000);
      final s = calcSettlement(finalInvoice: fin, oldDebt: 1500000, deposit: 1000000);
      expect(s.totalOwed, 3500000);
      expect(s.depositUsed, 1000000);
      expect(s.refund, 0);
      expect(s.extraToPay, 2500000);
    });

    test('cọc vừa đủ', () {
      final s = calcSettlement(
          finalInvoice: inv(12, 1000000), oldDebt: 0, deposit: 1000000);
      expect(s.refund, 0);
      expect(s.extraToPay, 0);
      expect(s.depositUsed, 1000000);
    });

    test('không cọc -> khách đóng đủ', () {
      final s = calcSettlement(
          finalInvoice: inv(12, 800000), oldDebt: 200000, deposit: 0);
      expect(s.extraToPay, 1000000);
      expect(s.refund, 0);
    });

    test('HĐ cuối đã có nợ kết chuyển và đã thu một phần', () {
      final fin = inv(12, 1000000, paid: 400000, prevDebt: 300000);
      final s = calcSettlement(finalInvoice: fin, oldDebt: 0, deposit: 500000);
      expect(s.finalDue, 900000); // 1.000.000 + 300.000 - 400.000
      expect(s.depositUsed, 500000);
      expect(s.extraToPay, 400000);
    });

    test('HĐ cuối đã thu dư -> không phải trả, hoàn đủ cọc', () {
      final fin = inv(12, 500000, paid: 700000);
      final s = calcSettlement(finalInvoice: fin, oldDebt: 0, deposit: 1000000);
      expect(s.finalDue, 0);
      expect(s.refund, 1000000);
    });
  });

  group('buildReceiptLines', () {
    test('bỏ dòng 0đ, có khấu trừ và nợ cũ', () {
      final fin = buildFinalInvoice(FinalInvoiceInput(
        roomId: 1,
        tenantId: 1,
        moveOut: DateTime(2026, 12, 10),
        rentFee: 968000,
        elecOld: 0,
        elecNew: 10,
        elecUnitPrice: 3500,
        waterOld: 0,
        waterNew: 0,
        waterUnitPrice: 20000,
        deductions: const [DeductionItem('Vỡ cửa', 200000)],
      ));
      final lines = buildReceiptLines(
          fin, const [DeductionItem('Vỡ cửa', 200000)], 500000);
      final labels = lines.map((l) => l.label).toList();
      expect(labels, contains('Tiền phòng'));
      expect(labels.any((l) => l.startsWith('Điện')), isTrue);
      expect(labels.any((l) => l.startsWith('Nước')), isFalse);
      expect(labels, contains('Khấu trừ: Vỡ cửa'));
      expect(labels, contains('Nợ các tháng trước'));
      expect(labels, isNot(contains('Internet')));
      expect(lines.firstWhere((l) => l.label == 'Nợ các tháng trước').amount,
          500000);
    });
  });
}
