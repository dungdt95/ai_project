import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/models/expense.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/utils/finance_calc.dart';

Expense exp(String cat, int amount, {int? meter, int loc = 1}) => Expense(
    locationId: loc,
    month: 12,
    year: 2026,
    category: cat,
    title: ExpenseCategory.label(cat),
    amount: amount,
    meterUsed: meter);

Invoice inv(int elecUsed, int waterUsed) => Invoice(
    roomId: 1,
    month: 12,
    year: 2026,
    rentFee: 1000000,
    elecOld: 100,
    elecNew: 100 + elecUsed,
    waterOld: 10,
    waterNew: 10 + waterUsed);

void main() {
  group('Expense model', () {
    test('nhãn tiếng Việt từng hạng mục', () {
      expect(ExpenseCategory.label(ExpenseCategory.electricTotal), 'Điện tổng');
      expect(ExpenseCategory.label(ExpenseCategory.waterTotal), 'Nước tổng');
      expect(ExpenseCategory.label(ExpenseCategory.internet), 'Internet');
      expect(ExpenseCategory.label(ExpenseCategory.repair), 'Sửa chữa');
      expect(ExpenseCategory.label(ExpenseCategory.rentCost),
          'Tiền thuê lại nhà');
      expect(ExpenseCategory.label(ExpenseCategory.other), 'Khác');
      expect(ExpenseCategory.label('lạ'), 'Khác');
    });

    test('toMap/fromMap khứ hồi; fromMap đọc an toàn khi thiếu cột', () {
      final e = Expense(
        id: 3,
        locationId: 2,
        month: 11,
        year: 2026,
        category: ExpenseCategory.waterTotal,
        title: 'Nước T11',
        amount: 450000,
        meterUsed: 30,
        expenseDate: DateTime(2026, 11, 28),
        receiptImagePath: 'media/receipts/e1.jpg',
        notes: 'ghi chú',
      );
      final r = Expense.fromMap(e.toMap());
      expect(r.id, 3);
      expect(r.locationId, 2);
      expect(r.category, ExpenseCategory.waterTotal);
      expect(r.meterUsed, 30);
      expect(r.expenseDate, DateTime(2026, 11, 28));
      expect(r.receiptImagePath, 'media/receipts/e1.jpg');

      final minimal = Expense.fromMap({
        'location_id': 1,
        'month': 1,
        'year': 2026,
        'category': 'internet',
        'title': 'x',
        'amount': 5,
      });
      expect(minimal.meterUsed, isNull);
      expect(minimal.receiptImagePath, isNull);
    });

    test('chỉ điện/nước tổng có meter_used', () {
      expect(ExpenseCategory.hasMeter(ExpenseCategory.electricTotal), isTrue);
      expect(ExpenseCategory.hasMeter(ExpenseCategory.waterTotal), isTrue);
      expect(ExpenseCategory.hasMeter(ExpenseCategory.repair), isFalse);
    });
  });

  group('Thu – Chi', () {
    test('tổng chi và theo hạng mục', () {
      final list = [
        exp(ExpenseCategory.electricTotal, 3000000),
        exp(ExpenseCategory.repair, 500000),
        exp(ExpenseCategory.repair, 250000),
      ];
      expect(totalExpense(list), 3750000);
      expect(totalExpense(const []), 0);
      final by = totalByCategory(list);
      expect(by[ExpenseCategory.repair], 750000);
      expect(by[ExpenseCategory.electricTotal], 3000000);
      expect(by.containsKey(ExpenseCategory.internet), isFalse);
    });

    test('lợi nhuận ròng = thực thu − tổng chi (có thể âm)', () {
      expect(netProfit(collected: 10000000, totalExpense: 3750000), 6250000);
      expect(netProfit(collected: 1000000, totalExpense: 3000000), -2000000);
      expect(netProfit(collected: 0, totalExpense: 0), 0);
    });
  });

  group('Đối chiếu điện/nước', () {
    test('không có meter_used -> null (không hiện thẻ)', () {
      final invoices = [inv(100, 5)];
      expect(
          reconcileElectric(
              invoices, [exp(ExpenseCategory.electricTotal, 1000000)]),
          isNull);
      expect(reconcileWater(invoices, [exp(ExpenseCategory.repair, 5)]),
          isNull);
      expect(
          reconcileElectric(
              invoices, [exp(ExpenseCategory.electricTotal, 1, meter: 0)]),
          isNull);
    });

    test('hao hụt 5% -> không cảnh báo', () {
      final r = reconcileElectric([inv(500, 0), inv(450, 0)],
          [exp(ExpenseCategory.electricTotal, 3000000, meter: 1000)])!;
      expect(r.roomsUsed, 950);
      expect(r.billUsed, 1000);
      expect(r.diff, 50);
      expect(r.lossPercent, closeTo(5.0, 1e-9));
      expect(r.isWarning, isFalse);
    });

    test('hao hụt đúng 10% chưa cảnh báo; trên 10% thì cảnh báo', () {
      final ten = reconcileElectric([inv(900, 0)],
          [exp(ExpenseCategory.electricTotal, 1, meter: 1000)])!;
      expect(ten.lossPercent, closeTo(10.0, 1e-9));
      expect(ten.isWarning, isFalse);

      final over = reconcileElectric([inv(890, 0)],
          [exp(ExpenseCategory.electricTotal, 1, meter: 1000)])!;
      expect(over.lossPercent, closeTo(11.0, 1e-9));
      expect(over.isWarning, isTrue);
    });

    test('nhiều hóa đơn nhà nước cộng lại; điện và nước tách riêng', () {
      final expenses = [
        exp(ExpenseCategory.electricTotal, 1, meter: 600),
        exp(ExpenseCategory.electricTotal, 1, meter: 400),
        exp(ExpenseCategory.waterTotal, 1, meter: 100),
      ];
      final invoices = [inv(800, 40), inv(100, 30)];
      final e = reconcileElectric(invoices, expenses)!;
      expect(e.billUsed, 1000);
      expect(e.roomsUsed, 900);
      final w = reconcileWater(invoices, expenses)!;
      expect(w.billUsed, 100);
      expect(w.roomsUsed, 70);
      expect(w.diff, 30);
      expect(w.isWarning, isTrue); // 30%
    });

    test('phòng dùng nhiều hơn hóa đơn -> chênh lệch âm, không cảnh báo', () {
      final r = reconcileElectric([inv(1100, 0)],
          [exp(ExpenseCategory.electricTotal, 1, meter: 1000)])!;
      expect(r.diff, -100);
      expect(r.lossPercent, closeTo(-10.0, 1e-9));
      expect(r.isWarning, isFalse);
    });
  });
}
