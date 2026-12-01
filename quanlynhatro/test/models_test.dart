import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/models/location.dart';

void main() {
  Invoice sample({int extraFee = 0}) => Invoice(
        id: 7,
        roomId: 3,
        tenantId: 2,
        month: 12,
        year: 2026,
        rentFee: 2000000,
        internetFee: 100000,
        elevatorFee: 50000,
        washingFee: 30000,
        elecOld: 100,
        elecNew: 150,
        elecUnitPrice: 3500,
        waterOld: 10,
        waterNew: 14,
        waterUnitPrice: 32000,
        extraFee: extraFee,
        extraFeeNote: 'Ghi chú phí',
        notes: 'Ghi chú HĐ',
        createdAt: DateTime(2026, 12, 1),
      );

  group('Invoice.total', () {
    test('cộng đủ các khoản', () {
      // 2.000.000 + 100.000 + 50.000 + 30.000 + 50*3500 + 4*32000
      expect(sample().total,
          2000000 + 100000 + 50000 + 30000 + 175000 + 128000);
    });

    test('cộng phụ phí dương', () {
      expect(sample(extraFee: 50000).total, sample().total + 50000);
    });

    test('trừ giảm trừ (extraFee âm)', () {
      expect(sample(extraFee: -100000).total, sample().total - 100000);
    });

    test('số mới < số cũ không làm tiền điện âm', () {
      final inv = Invoice(
          roomId: 1,
          month: 1,
          year: 2026,
          rentFee: 0,
          elecOld: 50,
          elecNew: 10);
      expect(inv.elecUsed, 0);
      expect(inv.total, 0);
    });
  });

  group('Invoice toMap/fromMap', () {
    test('round-trip giữ nguyên mọi trường', () {
      final inv = sample(extraFee: -20000);
      final back = Invoice.fromMap(inv.toMap());
      expect(back.toMap(), inv.toMap());
      expect(back.total, inv.total);
      expect(back.extraFee, -20000);
      expect(back.extraFeeNote, 'Ghi chú phí');
      expect(back.notes, 'Ghi chú HĐ');
    });

    test('fromMap thiếu cột mới -> mặc định an toàn', () {
      final map = sample().toMap()
        ..remove('extra_fee')
        ..remove('extra_fee_note')
        ..remove('notes');
      final inv = Invoice.fromMap(map);
      expect(inv.extraFee, 0);
      expect(inv.extraFeeNote, isNull);
      expect(inv.notes, isNull);
    });

    test('is_paid/paid_date', () {
      final inv =
          sample().copyWith(isPaid: true, paidDate: DateTime(2026, 12, 5));
      final back = Invoice.fromMap(inv.toMap());
      expect(back.isPaid, isTrue);
      expect(back.paidDate, DateTime(2026, 12, 5));
    });
  });

  group('Invoice.copyWith clearPaidDate (B6)', () {
    test('clearPaidDate: true xóa paidDate', () {
      final paid =
          sample().copyWith(isPaid: true, paidDate: DateTime(2026, 12, 5));
      final unpaid = paid.copyWith(isPaid: false, clearPaidDate: true);
      expect(unpaid.paidDate, isNull);
      expect(unpaid.isPaid, isFalse);
      expect(unpaid.toMap()['paid_date'], isNull);
    });

    test('mặc định giữ paidDate cũ', () {
      final paid =
          sample().copyWith(isPaid: true, paidDate: DateTime(2026, 12, 5));
      expect(paid.copyWith(notes: 'x').paidDate, DateTime(2026, 12, 5));
    });

    test('copyWith extraFee', () {
      expect(sample().copyWith(extraFee: 5).extraFee, 5);
      expect(sample(extraFee: 9).copyWith().extraFee, 9);
    });
  });

  group('Location.bankBin', () {
    test('toMap/fromMap/copyWith', () {
      const loc = Location(name: 'A', bankName: 'ACB', bankBin: '970416');
      final back = Location.fromMap(loc.toMap());
      expect(back.bankBin, '970416');
      expect(loc.copyWith(name: 'B').bankBin, '970416');
      expect(loc.copyWith(bankBin: '970436').bankBin, '970436');
      expect(loc.copyWith(clearBankBin: true).bankBin, isNull);
    });

    test('fromMap thiếu bank_bin -> null', () {
      expect(Location.fromMap({'id': 1, 'name': 'A'}).bankBin, isNull);
    });
  });
}
