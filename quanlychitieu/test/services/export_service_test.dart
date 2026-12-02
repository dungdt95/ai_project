import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/models/bank.dart';
import 'package:quanlychitieu/data/models/bank_deposit.dart';
import 'package:quanlychitieu/data/models/borrower.dart';
import 'package:quanlychitieu/data/models/category.dart';
import 'package:quanlychitieu/data/models/loan.dart';
import 'package:quanlychitieu/data/models/loan_payment.dart';
import 'package:quanlychitieu/data/models/transaction.dart';
import 'package:quanlychitieu/data/models/wallet.dart';
import 'package:quanlychitieu/services/export_service.dart';
import 'package:quanlychitieu/services/export_tables.dart';

const _ts = '2026-01-01T00:00:00.000';

Transaction _tx({
  required String type,
  required double amount,
  String date = '2026-11-15',
  String? note,
  String cat = 'Ăn uống',
  int? walletId = 1,
  int? targetWalletId,
  String? walletName = 'Tiền mặt',
  String? targetWalletName,
  String? refType,
}) =>
    Transaction(
      type: type,
      amount: amount,
      categoryId: 1,
      date: date,
      note: note,
      walletId: walletId,
      targetWalletId: targetWalletId,
      refType: refType,
      createdAt: _ts,
      updatedAt: _ts,
      walletName: walletName,
      targetWalletName: targetWalletName,
      category: Category(id: 1, name: cat, type: type, icon: 'x', color: '#000000'),
    );

ExportInput _input() {
  final loan = Loan(
    borrowerId: 1,
    amount: 10000000,
    loanDate: '2026-10-01',
    expectedReturnDate: '2026-12-31',
    interestRate: 0,
    status: 'partial',
    direction: LoanDirection.borrow,
    createdAt: _ts,
    updatedAt: _ts,
    borrower: const Borrower(id: 1, name: 'Anh Ba'),
    payments: const [LoanPayment(loanId: 1, amount: 3000000, paidDate: '2026-11-01')],
  );
  return ExportInput(
    range: const ExportRange.all(),
    transactions: [
      _tx(type: 'expense', amount: 55000, note: 'ăn phở, "ngon"'),
      _tx(type: 'income', amount: 15000000, cat: 'Lương'),
      _tx(
        type: 'transfer',
        amount: 2000000,
        cat: 'Chuyển tiền',
        targetWalletId: 2,
        targetWalletName: 'MB Bank',
      ),
      _tx(
        type: 'transfer',
        amount: 5000000,
        cat: 'Chuyển tiền',
        walletId: null,
        walletName: null,
        targetWalletId: 2,
        targetWalletName: 'MB Bank',
        refType: TxRef.loanIn,
      ),
    ],
    categoryTotals: const [
      CategoryTotalRow('expense', 'Ăn uống', 75),
      CategoryTotalRow('expense', 'Đi lại', 25),
      CategoryTotalRow('income', 'Lương', 100),
    ],
    wallets: const [
      WalletBalance(
          Wallet(id: 1, name: 'Tiền mặt', type: 'cash', isDefault: true, createdAt: _ts), 1500000),
      WalletBalance(
          Wallet(id: 3, name: 'Visa', type: 'credit', creditLimit: 20000000, createdAt: _ts),
          -300000),
    ],
    deposits: [
      BankDeposit(
        bankId: 1,
        amount: 100000000,
        interestRate: 5.5,
        startDate: '2026-01-01',
        dueDate: '2027-01-01',
        createdAt: _ts,
        updatedAt: _ts,
        bank: const Bank(id: 1, code: 'MB', name: 'MB'),
      ),
    ],
    loans: [loan],
  );
}

void main() {
  group('csvEscape', () {
    test('giữ nguyên chuỗi thường', () => expect(csvEscape('ăn phở'), 'ăn phở'));
    test('bọc ngoặc kép khi có dấu phẩy', () => expect(csvEscape('a,b'), '"a,b"'));
    test('nhân đôi ngoặc kép', () => expect(csvEscape('nói "hi"'), '"nói ""hi"""'));
    test('bọc khi có xuống dòng', () {
      expect(csvEscape('a\nb'), '"a\nb"');
      expect(csvEscape('a\r\nb'), '"a\r\nb"');
    });
  });

  group('buildExportSheets', () {
    final sheets = buildExportSheets(_input());
    ExportSheet sheet(String name) => sheets.firstWhere((s) => s.name == name);

    test('đủ 5 sheet theo thứ tự', () {
      expect(sheets.map((s) => s.name),
          ['Giao dịch', 'Tổng hợp danh mục', 'Ví', 'Tiền gửi', 'Vay nợ']);
    });

    test('giao dịch: chi, thu, chuyển tiền giữa ví và chuyển tiền liên kết', () {
      final rows = sheet('Giao dịch').rows;
      expect(rows[0], ['15/11/2026', 'Chi tiêu', 'Ăn uống', 'Tiền mặt', '', 55000, 'ăn phở, "ngon"']);
      expect(rows[1][1], 'Thu nhập');
      expect(rows[2], ['15/11/2026', 'Chuyển tiền', 'Chuyển tiền', 'Tiền mặt', 'MB Bank', 2000000, '']);
      // Phía NULL của giao dịch liên kết hiện tên khoản vay.
      expect(rows[3][3], 'Khoản vay');
      expect(rows[3][4], 'MB Bank');
    });

    test('tổng hợp danh mục: tỷ lệ theo từng loại', () {
      final rows = sheet('Tổng hợp danh mục').rows;
      expect(rows[0], ['Chi tiêu', 'Ăn uống', 75, 75.0]);
      expect(rows[1][3], 25.0);
      expect(rows[2], ['Thu nhập', 'Lương', 100, 100.0]);
    });

    test('ví: số dư và ghi chú', () {
      final rows = sheet('Ví').rows;
      expect(rows[0], ['Tiền mặt', 'Tiền mặt', 1500000, null, 'Mặc định']);
      expect(rows[1][2], -300000);
      expect(rows[1][3], 20000000);
    });

    test('vay nợ có chiều, đã trả, còn lại', () {
      final row = sheet('Vay nợ').rows.single;
      expect(row[0], 'Đi vay');
      expect(row[1], 'Anh Ba');
      expect(row[3], 3000000);
      expect(row[4], 7000000);
      expect(row[8], 'Trả một phần');
    });

    test('tiền gửi', () {
      final row = sheet('Tiền gửi').rows.single;
      expect(row[0], 'MB');
      expect(row[5], 'Đang gửi');
    });
  });

  group('sheetToCsv', () {
    test('có BOM, escape đúng và dòng kết thúc CRLF', () {
      final csv = sheetToCsv(const ExportSheet('x', ['Tên', 'Tiền'], [
        ['a,b', 1500000],
        ['nói "hi"\nxuống dòng', 2.5],
        [null, 0],
      ]));
      expect(csv.startsWith('﻿'), isTrue);
      expect(csv, '﻿Tên,Tiền\r\n"a,b",1500000\r\n"nói ""hi""\nxuống dòng",2.5\r\n,0\r\n');
    });

    test('chữ bắt đầu bằng = + - @ không bị Excel hiểu là công thức', () {
      final csv = sheetToCsv(const ExportSheet('x', ['Ghi chú'], [
        ['=1+1'],
        ['-cmd'],
      ]));
      expect(csv, contains("'=1+1"));
      expect(csv, contains("'-cmd"));
    });

    test('số âm vẫn là số', () {
      final csv = sheetToCsv(const ExportSheet('x', ['Số dư'], [
        [-300000],
      ]));
      expect(csv, contains('-300000'));
    });
  });

  group('ExportRange', () {
    final now = DateTime(2026, 12, 3);
    test('tháng này / năm nay', () {
      final m = ExportRange.thisMonth(now);
      expect((m.start, m.end), ('2026-12-01', '2026-12-31'));
      final y = ExportRange.thisYear(now);
      expect((y.start, y.end), ('2026-01-01', '2026-12-31'));
    });
    test('tất cả không giới hạn', () {
      const r = ExportRange.all();
      expect(r.start, isNull);
      expect(r.queryStart, '0000-01-01');
    });
    test('tùy chọn', () {
      final r = ExportRange.custom(DateTime(2026, 11, 1), DateTime(2026, 11, 15));
      expect((r.start, r.end), ('2026-11-01', '2026-11-15'));
    });
  });

  test('encodeXlsx: đủ sheet, tiếng Việt và số đọc lại đúng', () {
    final bytes = encodeXlsx(buildExportSheets(_input()));
    final excel = Excel.decodeBytes(bytes);
    expect(excel.tables.keys.toSet(),
        {'Giao dịch', 'Tổng hợp danh mục', 'Ví', 'Tiền gửi', 'Vay nợ'});
    final tx = excel.tables['Giao dịch']!;
    expect(tx.rows.length, 5); // tiêu đề + 4 giao dịch
    expect(tx.rows[0][0]!.value.toString(), 'Ngày');
    expect(tx.rows[1][2]!.value.toString(), 'Ăn uống');
    expect(tx.rows[1][6]!.value.toString(), 'ăn phở, "ngon"');
    expect(tx.rows[1][5]!.value.toString(), '55000');
  });
}
