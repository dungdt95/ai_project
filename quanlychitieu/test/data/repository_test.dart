import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/models/category.dart';
import 'package:quanlychitieu/data/models/bank_deposit.dart';
import 'package:quanlychitieu/data/models/loan.dart';
import 'package:quanlychitieu/data/models/transaction.dart';
import 'package:quanlychitieu/data/models/loan_payment.dart';
import 'package:quanlychitieu/data/models/transaction_filter.dart';
import 'package:quanlychitieu/data/repositories/category_repository.dart';
import 'package:quanlychitieu/data/repositories/deposit_repository.dart';
import 'package:quanlychitieu/data/repositories/finance_summary_repository.dart';
import 'package:quanlychitieu/data/repositories/loan_repository.dart';
import 'package:quanlychitieu/data/repositories/transaction_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import '../helpers/seed.dart';
import '../helpers/test_db.dart';

void main() {
  late Database db;

  setUp(() async => db = await setUpAppDb());
  tearDown(tearDownAppDb);

  test('escapeLike escape %, _ và dấu gạch chéo ngược', () {
    expect(escapeLike('a%b_c'), r'a\%b\_c');
    expect(escapeLike(r'a\b'), r'a\\b');
  });

  group('LoanRepository.getTotalOutstanding', () {
    test('vay 10tr, trả 2tr + 3tr → còn 5tr (không bị nhân đôi do nhiều lần trả)', () async {
      final b = await addBorrower(db);
      final loan = await addLoan(db, borrowerId: b, amount: 10000000, status: 'partial');
      await addPayment(db, loan, 2000000);
      await addPayment(db, loan, 3000000);
      expect(await LoanRepository().getTotalOutstanding(), 5000000);
    });

    test('cộng đúng nhiều khoản, bỏ khoản đã trả đủ', () async {
      final b = await addBorrower(db);
      final l1 = await addLoan(db, borrowerId: b, amount: 10000000, status: 'partial');
      await addPayment(db, l1, 2000000);
      await addPayment(db, l1, 3000000);
      await addLoan(db, borrowerId: b, amount: 4000000);
      final paid = await addLoan(db, borrowerId: b, amount: 1000000, status: 'paid');
      await addPayment(db, paid, 1000000);
      expect(await LoanRepository().getTotalOutstanding(), 9000000);
    });

    test('trả dư không làm âm tổng', () async {
      final b = await addBorrower(db);
      final loan = await addLoan(db, borrowerId: b, amount: 1000000, status: 'partial');
      await addPayment(db, loan, 1500000);
      expect(await LoanRepository().getTotalOutstanding(), 0);
    });

    test('không có khoản vay → 0', () async {
      expect(await LoanRepository().getTotalOutstanding(), 0);
    });
  });

  group('LoanRepository payments', () {
    test('xóa lần trả tính lại trạng thái', () async {
      final repo = LoanRepository();
      final b = await addBorrower(db);
      final loan = await addLoan(db, borrowerId: b, amount: 1000000);
      final p1 = await repo.insertPayment(
          LoanPayment(loanId: loan, amount: 400000, paidDate: '2026-02-01'));
      expect((await repo.getById(loan))!.status, 'partial');
      await repo.insertPayment(
          LoanPayment(loanId: loan, amount: 600000, paidDate: '2026-02-02'));
      expect((await repo.getById(loan))!.status, 'paid');

      final latest = (await repo.getPayments(loan)).first;
      await repo.deletePayment(latest.id!, loan);
      expect((await repo.getById(loan))!.status, 'partial');
      await repo.deletePayment(p1, loan);
      expect((await repo.getById(loan))!.status, 'unpaid');
    });

    test('xóa lần trả cuối của khoản quá hạn → overdue', () async {
      final repo = LoanRepository();
      final b = await addBorrower(db);
      final loan = await addLoan(db, borrowerId: b, amount: 1000000, due: '2020-01-01');
      final p = await repo.insertPayment(
          LoanPayment(loanId: loan, amount: 100000, paidDate: '2026-02-01'));
      await repo.deletePayment(p, loan);
      expect((await repo.getById(loan))!.status, 'overdue');
    });

    test('sửa khoản vay tính lại trạng thái theo số đã trả', () async {
      final repo = LoanRepository();
      final b = await addBorrower(db);
      final id = await addLoan(db, borrowerId: b, amount: 1000000);
      await repo.insertPayment(LoanPayment(loanId: id, amount: 400000, paidDate: '2026-02-01'));
      // Form sửa luôn gửi status mặc định (unpaid); repo phải tính lại.
      await repo.update(Loan(
        id: id,
        borrowerId: b,
        amount: 1000000,
        loanDate: '2026-01-01',
        expectedReturnDate: '2099-01-01',
        createdAt: 'x',
        updatedAt: 'x',
      ));
      expect((await repo.getById(id))!.status, 'partial');
    });

    test('getAll(borrowerId) chỉ lấy khoản của người đó', () async {
      final a = await addBorrower(db, 'A');
      final c = await addBorrower(db, 'C');
      await addLoan(db, borrowerId: a, amount: 1);
      await addLoan(db, borrowerId: c, amount: 2);
      final loans = await LoanRepository().getAll(borrowerId: c);
      expect(loans.map((l) => l.amount), [2]);
    });
  });

  group('FinanceSummaryRepository', () {
    test('kịch bản §1: thu 10tr, chi tiền mặt 2tr, chi tín dụng 1tr, sổ 5tr, cho vay còn 3tr', () async {
      await addTx(db, type: 'income', amount: 10000000, date: '2026-05-02', paymentMethod: 'cash');
      await addTx(db, type: 'expense', amount: 2000000, date: '2026-05-03', paymentMethod: 'cash');
      await addTx(db, type: 'expense', amount: 1000000, date: '2026-05-04', paymentMethod: 'credit');
      await addDeposit(db, amount: 5000000);
      final b = await addBorrower(db);
      final loan = await addLoan(db, borrowerId: b, amount: 4000000, status: 'partial');
      await addPayment(db, loan, 1000000);

      final repo = FinanceSummaryRepository();
      final month = await repo.periodSummary('2026-05-01', '2026-05-31');
      expect(month.income, 10000000);
      expect(month.expense, 3000000);
      expect(month.creditExpense, 1000000);
      expect(month.balance, 7000000);

      final worth = await repo.netWorth(today: '2026-05-31');
      expect(worth.cash, 8000000);
      expect(worth.deposits, 5000000);
      expect(worth.lent, 3000000);
      expect(worth.creditDebt, 1000000);
      expect(worth.total, 15000000);
    });

    test('giao dịch payment_method NULL tính là tiền mặt', () async {
      await addTx(db, type: 'income', amount: 500, date: '2026-05-01');
      await addTx(db, type: 'expense', amount: 200, date: '2026-05-01');
      final worth = await FinanceSummaryRepository().netWorth(today: '2026-05-31');
      expect(worth.cash, 300);
      expect(worth.creditDebt, 0);
    });

    test('netWorth bỏ giao dịch sau ngày chốt; transfer không bị tính', () async {
      await addTx(db, type: 'income', amount: 1000, date: '2026-05-01');
      await addTx(db, type: 'income', amount: 9999, date: '2026-06-01');
      await addTx(db,
          type: 'transfer',
          amount: 777,
          date: '2026-05-01',
          categoryId: await categoryId(db, 'Chuyển tiền', 'transfer'),
          walletId: await walletOfType(db, 'cash'),
          targetWalletId: await walletOfType(db, 'bank'));
      final repo = FinanceSummaryRepository();
      expect((await repo.netWorth(today: '2026-05-31')).cash, 1000);
      final p = await repo.periodSummary('2026-05-01', '2026-05-31');
      expect(p.income, 1000);
      expect(p.expense, 0);
    });

    test('sổ đã tất toán không tính vào tài sản', () async {
      await addDeposit(db, amount: 5000000, status: 'closed');
      expect((await FinanceSummaryRepository().netWorth(today: '2026-05-31')).deposits, 0);
    });
  });

  group('TransactionRepository.getAll(filter)', () {
    late TransactionRepository repo;
    late int food;

    setUp(() async {
      repo = TransactionRepository();
      food = await categoryId(db, 'Ăn uống', 'expense');
      final shopping = await categoryId(db, 'Mua sắm', 'expense');
      await addTx(db, type: 'expense', amount: 50000, date: '2026-05-01', paymentMethod: 'cash', note: 'phở bò', categoryId: food);
      await addTx(db, type: 'expense', amount: 100000, date: '2026-05-02', paymentMethod: 'qr', note: 'giảm 50% giá', categoryId: food);
      await addTx(db, type: 'expense', amount: 300000, date: '2026-05-03', paymentMethod: 'credit', note: 'tên_file', categoryId: shopping);
      await addTx(db, type: 'expense', amount: 20000, date: '2026-05-04', categoryId: food);
      await addTx(db, type: 'income', amount: 9000000, date: '2026-05-05', paymentMethod: 'qr');
    });

    test('lọc theo type và khoảng ngày', () async {
      final r = await repo.getAll(const TransactionFilter(
          type: 'expense', startDate: '2026-05-02', endDate: '2026-05-03'));
      expect(r.map((t) => t.amount), [300000, 100000]);
    });

    test('từ khóa khớp ghi chú hoặc tên danh mục', () async {
      expect((await repo.getAll(const TransactionFilter(keyword: 'phở'))).length, 1);
      expect((await repo.getAll(const TransactionFilter(keyword: 'Mua sắm'))).length, 1);
      expect((await repo.getAll(const TransactionFilter(keyword: 'Ăn uống'))).length, 3);
    });

    test('escape % và _ trong từ khóa', () async {
      expect((await repo.getAll(const TransactionFilter(keyword: '%'))).map((t) => t.note),
          ['giảm 50% giá']);
      expect((await repo.getAll(const TransactionFilter(keyword: '_'))).map((t) => t.note),
          ['tên_file']);
      expect(await repo.getAll(const TransactionFilter(keyword: r'\')), isEmpty);
    });

    test('từ khóa chứa dấu nháy không làm hỏng câu lệnh', () async {
      expect(await repo.getAll(const TransactionFilter(keyword: "' OR 1=1 --")), isEmpty);
    });

    test('phương thức cash gồm cả giao dịch NULL', () async {
      final cash = await repo.getAll(const TransactionFilter(paymentMethod: 'cash'));
      expect(cash.map((t) => t.amount).toSet(), {50000.0, 20000.0});
      final qr = await repo.getAll(const TransactionFilter(paymentMethod: 'qr'));
      expect(qr.length, 2);
    });

    test('khoảng tiền và danh mục', () async {
      final r = await repo.getAll(
          const TransactionFilter(type: 'expense', minAmount: 50000, maxAmount: 100000));
      expect(r.map((t) => t.amount).toSet(), {50000.0, 100000.0});
      final byCat = await repo.getAll(TransactionFilter(categoryId: food));
      expect(byCat.length, 3);
    });

    test('kết hợp nhiều điều kiện', () async {
      final r = await repo.getAll(TransactionFilter(
          categoryId: food, paymentMethod: 'qr', keyword: 'giảm', minAmount: 1));
      expect(r.length, 1);
    });
  });

  group('CategoryRepository.deleteIfUnused', () {
    Future<int> addCustomCategory() => CategoryRepository().insert(
        const Category(name: 'Tạm', type: 'expense', icon: 'category', color: '#9E9E9E'));

    test('danh mục đang có giao dịch → trả số giao dịch, không xóa, không crash', () async {
      final repo = CategoryRepository();
      final id = await addCustomCategory();
      await addTx(db, type: 'expense', amount: 1, date: '2026-05-01', categoryId: id);
      await addTx(db, type: 'expense', amount: 2, date: '2026-05-02', categoryId: id);
      expect(await repo.deleteIfUnused(id), 2);
      expect(await repo.getById(id), isNotNull);
    });

    test('danh mục không dùng → xóa được', () async {
      final repo = CategoryRepository();
      final id = await addCustomCategory();
      expect(await repo.deleteIfUnused(id), 0);
      expect(await repo.getById(id), isNull);
    });
  });

  group('DepositRepository', () {
    test('getAll(status) dùng tham số, getUpcoming theo cửa sổ ngày', () async {
      final repo = DepositRepository();
      await addDeposit(db, amount: 1, due: '2026-06-05');
      await addDeposit(db, amount: 2, due: '2026-06-20');
      await addDeposit(db, amount: 3, due: '2026-06-05', status: 'closed');
      expect((await repo.getAll(status: 'active')).length, 2);
      expect((await repo.getAll(status: "x' OR '1'='1")).length, 0);
      final up = await repo.getUpcoming(7, now: DateTime(2026, 6, 1));
      expect(up.map((d) => d.amount), [1.0]);
      expect((await repo.getById(up.first.id!))!.bank!.code, isNotEmpty);
    });
  });

  test('getMonthlyTotals chỉ lấy từ N tháng gần nhất', () async {
    await addTx(db, type: 'income', amount: 100, date: '2026-05-10');
    await addTx(db, type: 'expense', amount: 40, date: '2026-05-11');
    await addTx(db, type: 'income', amount: 999, date: '2025-01-10');
    final rows = await TransactionRepository().getMonthlyTotals(3, now: DateTime(2026, 6, 15));
    expect(rows.length, 1);
    expect(rows.first['month'], '2026-05');
    expect(rows.first['income'], 100);
    expect(rows.first['expense'], 40);
  });

  group('toMap ghi cả cột nullable (xóa giá trị phải xuống DB)', () {
    test('sửa giao dịch xóa ghi chú và phương thức → NULL', () async {
      final repo = TransactionRepository();
      final id = await addTx(db,
          type: 'expense', amount: 10, date: '2026-05-01', note: 'cà phê', paymentMethod: 'qr');
      final tx = (await repo.getAll()).first;
      await repo.update(Transaction(
        id: id,
        type: tx.type,
        amount: tx.amount,
        categoryId: tx.categoryId,
        date: tx.date,
        note: null,
        paymentMethod: null,
        createdAt: tx.createdAt,
        updatedAt: tx.updatedAt,
      ));
      final row = (await db.query('transactions', where: 'id = ?', whereArgs: [id])).first;
      expect(row['note'], isNull);
      expect(row['payment_method'], isNull);
    });

    test('sửa khoản vay xóa ghi chú → NULL', () async {
      final b = await addBorrower(db);
      final id = await addLoan(db, borrowerId: b, amount: 100);
      await db.update('loans', {'note': 'cũ'}, where: 'id = ?', whereArgs: [id]);
      final loan = (await LoanRepository().getById(id))!;
      expect(loan.note, 'cũ');
      await LoanRepository().update(Loan(
        id: id,
        borrowerId: b,
        amount: loan.amount,
        loanDate: loan.loanDate,
        expectedReturnDate: loan.expectedReturnDate,
        note: null,
        createdAt: loan.createdAt,
        updatedAt: loan.updatedAt,
      ));
      final row = (await db.query('loans', where: 'id = ?', whereArgs: [id])).first;
      expect(row['note'], isNull);
    });

    test('BankDeposit.toMap luôn có cột nullable (null → NULL)', () {
      final m = BankDeposit(
        bankId: 1,
        amount: 1,
        startDate: '2026-01-01',
        dueDate: '2026-02-01',
        createdAt: 'x',
        updatedAt: 'x',
      ).toMap();
      expect(m.containsKey('interest_rate'), isTrue);
      expect(m.containsKey('term_months'), isTrue);
      expect(m.containsKey('note'), isTrue);
      expect(m.containsKey('id'), isFalse);
    });
  });
}
