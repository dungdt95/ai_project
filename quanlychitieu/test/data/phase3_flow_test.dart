import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/core/utils/formatters.dart';
import 'package:quanlychitieu/data/models/bank_deposit.dart';
import 'package:quanlychitieu/data/models/loan.dart';
import 'package:quanlychitieu/data/models/loan_payment.dart';
import 'package:quanlychitieu/data/models/transaction.dart';
import 'package:quanlychitieu/data/repositories/budget_repository.dart';
import 'package:quanlychitieu/data/repositories/deposit_repository.dart';
import 'package:quanlychitieu/data/repositories/finance_summary_repository.dart';
import 'package:quanlychitieu/data/repositories/loan_repository.dart';
import 'package:quanlychitieu/data/repositories/transaction_repository.dart';
import 'package:quanlychitieu/data/repositories/wallet_repository.dart';
import 'package:quanlychitieu/services/contact_launcher.dart';
import 'package:quanlychitieu/services/notification_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import '../helpers/seed.dart';
import '../helpers/test_db.dart';

BankDeposit _dep({
  required int bankId,
  double amount = 100000000,
  double? rate = 6,
  String start = '2026-01-01',
  String due = '2026-07-02',
}) =>
    BankDeposit(
      bankId: bankId,
      amount: amount,
      interestRate: rate,
      startDate: start,
      dueDate: due,
      createdAt: 'c',
      updatedAt: 'u',
    );

Loan _loan({
  required int borrowerId,
  double amount = 5000000,
  String direction = LoanDirection.lend,
  String loanDate = '2026-01-01',
  String due = '2099-01-01',
  double rate = 0,
}) =>
    Loan(
      borrowerId: borrowerId,
      amount: amount,
      loanDate: loanDate,
      expectedReturnDate: due,
      interestRate: rate,
      direction: direction,
      createdAt: 'c',
      updatedAt: 'u',
    );

void main() {
  group('lãi dự kiến (thuần)', () {
    test('100tr, 6%/năm, 182 ngày ≈ 2,99tr', () {
      final d = _dep(bankId: 1, start: '2026-01-01', due: '2026-07-02');
      expect(d.termDays, 182);
      expect(d.estimatedInterest, closeTo(2991780.8, 1));
      expect(d.estimatedMaturityTotal, closeTo(102991780.8, 1));
    });

    test('6 tháng (181 ngày) ≈ 3tr', () {
      final d = _dep(bankId: 1, start: '2026-01-01', due: '2026-07-01');
      expect(d.estimatedInterest, closeTo(3000000, 30000));
    });

    test('không lãi suất / ngày đáo hạn trước ngày gửi → 0', () {
      expect(_dep(bankId: 1, rate: null).estimatedInterest, 0);
      expect(_dep(bankId: 1, rate: 0).estimatedInterest, 0);
      expect(_dep(bankId: 1, start: '2026-05-01', due: '2026-04-01').estimatedInterest, 0);
    });

    test('lãi ước tính khoản vay: đơn, trên gốc còn lại, chỉ khi có lãi suất', () {
      final loan = _loan(
          borrowerId: 1, amount: 10000000, rate: 12, loanDate: '2026-01-01', due: '2026-01-31');
      expect(loan.estimatedInterest(), closeTo(98630, 1));
      final paid = _loan(borrowerId: 1, amount: 10000000, rate: 12, due: '2026-01-31')
        ..payments = const [LoanPayment(loanId: 1, amount: 10000000, paidDate: '2026-01-10')];
      expect(paid.estimatedInterest(), 0);
      expect(_loan(borrowerId: 1, rate: 0).estimatedInterest(), 0);
    });
  });

  group('dịch vụ liên hệ', () {
    test('cleanPhone, tel/sms URI', () {
      expect(ContactLauncher.cleanPhone('0912 345-678'), '0912345678');
      expect(ContactLauncher.cleanPhone('+84 912.345.678'), '+84912345678');
      expect(ContactLauncher.telUri('0912 345 678').toString(), 'tel:0912345678');
      final sms = ContactLauncher.smsUri('0912345678', 'Chào A, 1 tr');
      expect(sms.scheme, 'sms');
      expect(sms.toString(), contains('0912345678'));
      expect(sms.toString(), isNot(contains('+')));
      expect(Uri.decodeComponent(sms.toString().split('body=').last), 'Chào A, 1 tr');
    });

    test('nội dung SMS nhắc nợ có tên, số còn lại và hạn', () {
      final text = ContactLauncher.debtReminderText(
          name: 'Bình', remaining: 2500000, dueDate: '2026-12-31');
      expect(text, contains('Bình'));
      expect(text, contains(formatCurrency(2500000)));
      expect(text, contains(formatDateFromString('2026-12-31')));
    });

    test('nội dung thông báo đi vay khác cho vay', () {
      final lend = NotificationService.loanReminderText('An', false);
      final borrow = NotificationService.loanReminderText('An', true);
      expect(borrow.body, 'Sắp đến hạn trả cho An');
      expect(lend.body, isNot(borrow.body));
      expect(lend.title, isNot(borrow.title));
    });
  });

  group('luồng tiền nội bộ', () {
    late Database db;
    late int cash, bank, bankId;
    late String today;
    final deps = DepositRepository();
    final loans = LoanRepository();
    final summary = FinanceSummaryRepository();
    final wallets = WalletRepository();

    setUp(() async {
      db = await setUpAppDb();
      cash = await walletOfType(db, 'cash');
      bank = await walletOfType(db, 'bank');
      bankId = (await db.query('banks', limit: 1)).first['id'] as int;
      today = toIso(DateTime.now());
      // Tiền có sẵn trong ví tiền mặt.
      await addTx(db, type: 'income', amount: 200000000, date: '2026-01-01', walletId: cash);
    });
    tearDown(tearDownAppDb);

    Future<double> net() async => (await summary.netWorth()).total;
    Future<double> cashBalance(int id) async =>
        (await wallets.balances()).firstWhere((b) => b.wallet.id == id).balance;
    Future<List<Map<String, Object?>>> linked([String? like]) => db.query('transactions',
        where: like == null ? 'ref_type IS NOT NULL' : 'ref_type LIKE ?',
        whereArgs: like == null ? null : [like],
        orderBy: 'id');

    group('giao dịch chuyển một phía', () {
      final repo = TransactionRepository();

      Transaction t({int? from, int? to, String? ref}) => Transaction(
          type: 'transfer',
          amount: 100,
          categoryId: 1,
          date: '2026-05-01',
          walletId: from,
          targetWalletId: to,
          refType: ref,
          createdAt: 'c',
          updatedAt: 'u');

      test('một phía NULL chỉ khi có ref_type; không bao giờ cả hai NULL', () async {
        expect(() => repo.insert(t(from: cash)), throwsA(isA<TransactionException>()));
        expect(() => repo.insert(t(to: cash)), throwsA(isA<TransactionException>()));
        expect(() => repo.insert(t(ref: 'deposit_open')), throwsA(isA<TransactionException>()));
        expect(() => repo.insert(t(from: cash, to: cash, ref: 'deposit_open')),
            throwsA(isA<TransactionException>()));
        final cat = (await db.query('categories', where: "type = 'transfer'")).first['id'] as int;
        Transaction withCat(Transaction x) => Transaction(
            type: x.type,
            amount: x.amount,
            categoryId: cat,
            date: x.date,
            walletId: x.walletId,
            targetWalletId: x.targetWalletId,
            refType: x.refType,
            refId: 1,
            createdAt: 'c',
            updatedAt: 'u');
        await repo.insert(withCat(t(from: cash, ref: 'deposit_open')));
        await repo.insert(withCat(t(to: cash, ref: 'deposit_close')));
      });

      test('số dư ví xử lý đúng phía NULL', () async {
        final before = await cashBalance(cash);
        await db.insert('transactions', {
          'type': 'transfer', 'amount': 1000.0, 'category_id': 1, 'date': '2026-05-01',
          'wallet_id': cash, 'target_wallet_id': null, 'ref_type': 'deposit_open', 'ref_id': 1,
          'created_at': 'c', 'updated_at': 'u',
        });
        expect(await cashBalance(cash), before - 1000);
        await db.insert('transactions', {
          'type': 'transfer', 'amount': 400.0, 'category_id': 1, 'date': '2026-05-01',
          'wallet_id': null, 'target_wallet_id': cash, 'ref_type': 'deposit_close', 'ref_id': 1,
          'created_at': 'c', 'updated_at': 'u',
        });
        expect(await cashBalance(cash), before - 600);
      });

      test('giao dịch liên kết không sửa/xóa trực tiếp qua TransactionRepository', () async {
        final id = await deps.insert(_dep(bankId: bankId), fromWalletId: cash);
        final tx = (await repo.getAll()).firstWhere((x) => x.refId == id);
        expect(tx.isLinked, isTrue);
        expect(tx.transferLabel, 'Tiền mặt → Sổ tiết kiệm');
        expect(() => repo.delete(tx.id!), throwsA(isA<TransactionException>()));
        expect(() => repo.update(tx), throwsA(isA<TransactionException>()));
        expect(await linked(), hasLength(1));
      });

      test('transfer có ref không lọt vào thu/chi, biểu đồ, ngân sách, lịch', () async {
        await db.insert('budgets',
            {'category_id': null, 'amount': 1000000.0, 'updated_at': 'x'});
        await deps.insert(_dep(bankId: bankId, start: today, due: '2099-01-01'),
            fromWalletId: cash);
        final b = await addBorrower(db);
        await loans.insert(_loan(borrowerId: b, loanDate: today), walletId: cash);
        final now = DateTime.now();
        final period = await summary.periodSummary(
            toIso(DateTime(now.year, now.month, 1)), toIso(DateTime(now.year, now.month + 1, 0)));
        expect(period.expense, 0);
        expect(period.income, 0);
        final status = await BudgetRepository().statusForMonth(now.year, now.month);
        expect(status.single.spent, 0);
        final daily = await TransactionRepository().getDailyTotals(now.year, now.month);
        expect(daily[today], isNull);
        expect(await TransactionRepository().getCategoryTotals('expense', today, today), isEmpty);
      });
    });

    group('sổ tiết kiệm', () {
      test('mở sổ trích ví: ví giảm, tiền gửi tăng, tài sản ròng không đổi', () async {
        final before = await net();
        final id = await deps.insert(_dep(bankId: bankId), fromWalletId: cash);
        expect(await net(), before);
        expect(await cashBalance(cash), 100000000);
        final tx = (await linked()).single;
        expect(tx['type'], 'transfer');
        expect(tx['wallet_id'], cash);
        expect(tx['target_wallet_id'], isNull);
        expect(tx['ref_type'], TxRef.depositOpen);
        expect(tx['ref_id'], id);
        expect(tx['amount'], 100000000.0);
        expect(tx['date'], '2026-01-01');
        expect(await deps.openWalletId(id), cash);
      });

      test('sổ/khoản vay ghi ngày tương lai chưa tính vào tài sản ròng', () async {
        final before = await net();
        final future = toIso(DateTime.now().add(const Duration(days: 7)));
        await deps.insert(_dep(bankId: bankId, start: future, due: '2099-01-01'),
            fromWalletId: cash);
        final b = await addBorrower(db);
        await loans.insert(_loan(borrowerId: b, loanDate: future), walletId: cash);
        expect(await net(), before);
        expect((await summary.netWorth(today: future)).total, before);
      });

      test('mở sổ không trích ví: không có giao dịch liên kết', () async {
        final id = await deps.insert(_dep(bankId: bankId));
        expect(await linked(), isEmpty);
        expect(await deps.openWalletId(id), isNull);
      });

      test('lỗi khi ghi giao dịch liên kết → không còn sổ nào (cùng một transaction)', () async {
        await expectLater(deps.insert(_dep(bankId: bankId), fromWalletId: 99999), throwsException);
        expect(await db.query('bank_deposits'), isEmpty);
        expect(await linked(), isEmpty);
      });

      test('tất toán: gốc về ví + thu nhập lãi "Đầu tư"; lưu closed_date, actual_interest', () async {
        final base = await net();
        final id = await deps.insert(_dep(bankId: bankId), fromWalletId: cash);
        await deps.close(id, actualInterest: 3000000, walletId: bank);

        final dep = await deps.getById(id);
        expect(dep!.status, 'closed');
        expect(dep.closedDate, today);
        expect(dep.actualInterest, 3000000);
        expect(await deps.getTotalActive(), 0);

        // Gốc 100tr + lãi 3tr về TK ngân hàng; tiền mặt đã trừ 100tr lúc mở sổ.
        expect(await cashBalance(bank), 103000000);
        expect(await cashBalance(cash), 100000000);
        expect(await net(), base + 3000000);

        final close = (await linked(TxRef.depositClose)).single;
        expect(close['type'], 'transfer');
        expect(close['wallet_id'], isNull);
        expect(close['target_wallet_id'], bank);
        expect(close['amount'], 100000000.0);
        final interest = (await linked(TxRef.depositInterest)).single;
        expect(interest['type'], 'income');
        expect(interest['wallet_id'], bank);
        expect(interest['amount'], 3000000.0);
        final cat = (await db.query('categories', where: 'id = ?', whereArgs: [interest['category_id']]))
            .single;
        expect(cat['name'], 'Đầu tư');
        expect(cat['type'], 'income');

        // Lãi là thu nhập thật, gốc chuyển về thì không.
        final now = DateTime.now();
        final period = await summary.periodSummary(
            toIso(DateTime(now.year, now.month, 1)), toIso(DateTime(now.year, now.month + 1, 0)));
        expect(period.income, 3000000);
      });

      test('sổ cũ không trích ví: tất toán vẫn đưa gốc vào ví, tài sản ròng không đổi', () async {
        final id = await deps.insert(_dep(bankId: bankId));
        final before = await net();
        await deps.close(id, actualInterest: 0, walletId: cash);
        expect(await net(), before);
        expect(await cashBalance(cash), 300000000);
        expect(await linked(TxRef.depositInterest), isEmpty);
      });

      test('không nhận gốc vào ví: chỉ ghi lãi', () async {
        final id = await deps.insert(_dep(bankId: bankId), fromWalletId: cash);
        await deps.close(id, actualInterest: 500000, walletId: cash, receivePrincipal: false);
        expect(await linked(TxRef.depositClose), isEmpty);
        expect(await linked(TxRef.depositInterest), hasLength(1));
        expect(await cashBalance(cash), 100500000);
      });

      test('tái tục cả lãi khi không nhận gốc: ví chỉ bị trích phần lãi, lãi không bị đếm 2 lần',
          () async {
        final base = await net();
        final id = await deps.insert(_dep(bankId: bankId), fromWalletId: cash);
        await deps.close(id, actualInterest: 5000000, walletId: cash, receivePrincipal: false);
        // Sổ mới = gốc 100tr (chuyển thẳng) + lãi 5tr (lấy lại từ ví).
        final renewed = await deps.insert(_dep(bankId: bankId, amount: 105000000),
            fromWalletId: cash, fromWalletAmount: 105000000 - 100000000);
        expect(await cashBalance(cash), 100000000);
        expect(await net(), base + 5000000);

        // Sửa gốc sổ mới chỉ đổi phần trích ví đúng bằng mức chênh.
        final dep = (await deps.getById(renewed))!;
        await deps.update(BankDeposit(
          id: renewed,
          bankId: bankId,
          amount: 102000000,
          interestRate: 6,
          startDate: dep.startDate,
          dueDate: dep.dueDate,
          createdAt: dep.createdAt,
          updatedAt: 'u2',
        ));
        expect((await linked(TxRef.depositOpen)).last['amount'], 2000000.0);
        expect(await net(), base + 5000000);
      });

      test('không chọn ví: chỉ đóng sổ; tất toán hai lần không nhân đôi giao dịch', () async {
        final id = await deps.insert(_dep(bankId: bankId), fromWalletId: cash);
        await deps.close(id, actualInterest: 1000);
        expect(await linked(TxRef.depositClose), isEmpty);
        expect(await linked(TxRef.depositInterest), isEmpty);
        await deps.close(id, actualInterest: 1000, walletId: cash);
        expect(await linked(TxRef.depositClose), isEmpty);
      });

      test('thiếu danh mục "Đầu tư" → dùng thu nhập "Khác"', () async {
        await db.delete('categories', where: "name = 'Đầu tư' AND type = 'income'");
        final id = await deps.insert(_dep(bankId: bankId), fromWalletId: cash);
        await deps.close(id, actualInterest: 10, walletId: cash);
        final tx = (await linked(TxRef.depositInterest)).single;
        final cat = (await db.query('categories', where: 'id = ?', whereArgs: [tx['category_id']]))
            .single;
        expect(cat['name'], 'Khác');
        expect(cat['type'], 'income');
      });

      test('sửa số gốc/ngày gửi cập nhật giao dịch liên kết', () async {
        final id = await deps.insert(_dep(bankId: bankId), fromWalletId: cash);
        final dep = (await deps.getById(id))!;
        await deps.update(BankDeposit(
          id: id,
          bankId: bankId,
          amount: 80000000,
          interestRate: 6,
          startDate: '2026-02-01',
          dueDate: dep.dueDate,
          createdAt: dep.createdAt,
          updatedAt: 'u2',
        ));
        final tx = (await linked(TxRef.depositOpen)).single;
        expect(tx['amount'], 80000000.0);
        expect(tx['date'], '2026-02-01');
        expect(await cashBalance(cash), 120000000);
      });

      test('xóa sổ xóa mọi giao dịch liên kết và trả ví về như cũ', () async {
        final before = await cashBalance(cash);
        final id = await deps.insert(_dep(bankId: bankId), fromWalletId: cash);
        await deps.close(id, actualInterest: 2000000, walletId: cash);
        expect(await linked(), hasLength(3));
        await deps.delete(id);
        expect(await linked(), isEmpty);
        expect(await db.query('bank_deposits'), isEmpty);
        expect(await cashBalance(cash), before);
      });
    });

    group('vay nợ', () {
      late int person;
      setUp(() async => person = await addBorrower(db, 'An'));

      test('cho vay trích ví: tài sản ròng không đổi', () async {
        final before = await net();
        final id = await loans.insert(_loan(borrowerId: person), walletId: cash);
        expect(await net(), before);
        expect(await cashBalance(cash), 195000000);
        final tx = (await linked()).single;
        expect(tx['ref_type'], TxRef.loanOut);
        expect(tx['ref_id'], id);
        expect(tx['wallet_id'], cash);
        expect(tx['target_wallet_id'], isNull);
      });

      test('đi vay 5tr nhận vào ví → tài sản ròng không đổi', () async {
        final before = await net();
        await loans.insert(_loan(borrowerId: person, direction: LoanDirection.borrow),
            walletId: cash);
        final w = await summary.netWorth();
        expect(w.borrowed, 5000000);
        expect(w.lent, 0);
        expect(w.total, before);
        expect(await cashBalance(cash), 205000000);
        final tx = (await linked()).single;
        expect(tx['ref_type'], TxRef.loanIn);
        expect(tx['wallet_id'], isNull);
        expect(tx['target_wallet_id'], cash);
      });

      test('đi vay 5tr không nhận vào ví → tài sản ròng giảm 5tr', () async {
        final before = await net();
        await loans.insert(_loan(borrowerId: person, direction: LoanDirection.borrow));
        expect(await net(), before - 5000000);
        expect(await linked(), isEmpty);
      });

      test('getTotalOutstanding theo chiều', () async {
        await loans.insert(_loan(borrowerId: person, amount: 3000000));
        await loans.insert(_loan(borrowerId: person, amount: 7000000, direction: LoanDirection.borrow));
        expect(await loans.getTotalOutstanding(LoanDirection.lend), 3000000);
        expect(await loans.getTotalOutstanding(LoanDirection.borrow), 7000000);
        expect(await loans.getTotalOutstanding(), 3000000);
      });

      test('trả nợ cho vay: tiền về ví, giao dịch liên kết trỏ tới payment', () async {
        final loanId = await loans.insert(_loan(borrowerId: person), walletId: cash);
        final before = await net();
        final pid = await loans.insertPayment(
            LoanPayment(loanId: loanId, amount: 2000000, paidDate: today),
            walletId: bank);
        expect(await net(), before);
        expect(await cashBalance(bank), 2000000);
        final tx = (await linked(TxRef.loanPayment)).single;
        expect(tx['ref_id'], pid);
        expect(tx['wallet_id'], isNull);
        expect(tx['target_wallet_id'], bank);
        expect(tx['date'], today);
        expect((await loans.getById(loanId))!.status, 'partial');
        expect(await loans.loanIdForRef(TxRef.loanPayment, pid), loanId);
      });

      test('trả nợ đi vay: tiền ra khỏi ví, tài sản ròng không đổi', () async {
        final loanId = await loans.insert(
            _loan(borrowerId: person, direction: LoanDirection.borrow),
            walletId: cash);
        final before = await net();
        await loans.insertPayment(LoanPayment(loanId: loanId, amount: 2000000, paidDate: today),
            walletId: cash);
        expect(await net(), before);
        expect(await cashBalance(cash), 203000000);
        final tx = (await linked(TxRef.loanPayment)).single;
        expect(tx['wallet_id'], cash);
        expect(tx['target_wallet_id'], isNull);
      });

      test('ghi trả nợ lỗi ví → không còn lần trả nào', () async {
        final loanId = await loans.insert(_loan(borrowerId: person));
        await expectLater(
            loans.insertPayment(LoanPayment(loanId: loanId, amount: 1, paidDate: today),
                walletId: 99999),
            throwsException);
        expect(await db.query('loan_payments'), isEmpty);
      });

      test('xóa lần trả xóa giao dịch liên kết và tính lại trạng thái', () async {
        final loanId = await loans.insert(_loan(borrowerId: person), walletId: cash);
        final pid = await loans.insertPayment(
            LoanPayment(loanId: loanId, amount: 5000000, paidDate: today),
            walletId: cash);
        expect((await loans.getById(loanId))!.status, 'paid');
        await loans.deletePayment(pid, loanId);
        expect(await linked(TxRef.loanPayment), isEmpty);
        expect(await linked(TxRef.loanOut), hasLength(1));
        expect((await loans.getById(loanId))!.status, 'unpaid');
      });

      test('xóa khoản vay xóa giao dịch của khoản vay và của mọi lần trả', () async {
        final loanId = await loans.insert(_loan(borrowerId: person), walletId: cash);
        for (final amount in [1000000.0, 500000.0]) {
          await loans.insertPayment(
              LoanPayment(loanId: loanId, amount: amount, paidDate: today),
              walletId: cash);
        }
        // Khoản vay khác không bị ảnh hưởng.
        final other = await loans.insert(_loan(borrowerId: person, amount: 100), walletId: cash);
        expect(await linked(), hasLength(4));
        await loans.delete(loanId);
        expect(await db.query('loan_payments'), isEmpty);
        final left = await linked();
        expect(left, hasLength(1));
        expect(left.single['ref_id'], other);
        expect(await cashBalance(cash), 200000000 - 100);
      });

      test('sửa số tiền/ngày vay cập nhật giao dịch liên kết', () async {
        final id = await loans.insert(_loan(borrowerId: person), walletId: cash);
        await loans.update(_loanWithId(id, person, amount: 6000000, loanDate: '2026-03-01'));
        final tx = (await linked(TxRef.loanOut)).single;
        expect(tx['amount'], 6000000.0);
        expect(tx['date'], '2026-03-01');
      });

      test('khoản vay cũ không có giao dịch liên kết: sửa không tự tạo', () async {
        final id = await loans.insert(_loan(borrowerId: person));
        await loans.update(_loanWithId(id, person, amount: 6000000, loanDate: '2026-03-01'));
        expect(await linked(), isEmpty);
      });
    });

    group('tóm tắt theo người', () {
      test('theo chiều; người chưa có khoản vay nào hiện ở cả hai; người chỉ có chiều kia thì ẩn',
          () async {
        final a = await addBorrower(db, 'A');
        final b = await addBorrower(db, 'B');
        await addBorrower(db, 'C');
        final lend = await loans.insert(_loan(borrowerId: a, amount: 1000));
        await loans.insertPayment(LoanPayment(loanId: lend, amount: 1000, paidDate: today));
        await loans.insert(_loan(borrowerId: b, amount: 2000, direction: LoanDirection.borrow));

        final lendNames = (await loans.getBorrowerSummary(LoanDirection.lend))
            .map((r) => r['name'])
            .toList();
        final borrowNames = (await loans.getBorrowerSummary(LoanDirection.borrow))
            .map((r) => r['name'])
            .toList();
        // A đã trả đủ vẫn hiện (đã từng có khoản vay chiều này).
        expect(lendNames, unorderedEquals(['A', 'C']));
        expect(borrowNames, unorderedEquals(['B', 'C']));

        final rowB = (await loans.getBorrowerSummary(LoanDirection.borrow))
            .firstWhere((r) => r['name'] == 'B');
        expect(rowB['outstanding'], 2000);
        expect(rowB['total_loans'], 1);
        final rowC = (await loans.getBorrowerSummary()).firstWhere((r) => r['name'] == 'C');
        expect(rowC['total_loans'], 0);
        expect(rowC['outstanding'], 0);
        expect(rowC['open_loans'], 0);
      });

      test('getAll lọc theo chiều', () async {
        final a = await addBorrower(db, 'A');
        await loans.insert(_loan(borrowerId: a));
        await loans.insert(_loan(borrowerId: a, direction: LoanDirection.borrow));
        expect(await loans.getAll(borrowerId: a, direction: LoanDirection.borrow), hasLength(1));
        expect(await loans.getAll(borrowerId: a), hasLength(2));
      });
    });

    group('quá hạn', () {
      late int person;
      setUp(() async => person = await addBorrower(db));

      test('đã trả một phần mà quá hạn → overdue (kể cả khi ghi/xóa lần trả)', () async {
        final id = await loans.insert(_loan(borrowerId: person, due: '2020-01-01'));
        final pid = await loans.insertPayment(
            LoanPayment(loanId: id, amount: 1000, paidDate: today));
        final loan = (await loans.getById(id))!;
        expect(loan.status, 'overdue');
        expect(loan.totalPaid, 1000); // "đã trả một phần" suy ra từ số đã trả
        await loans.deletePayment(pid, id);
        expect((await loans.getById(id))!.status, 'overdue');
      });

      test('trả đủ thì paid dù đã quá hạn; chưa quá hạn trả một phần là partial', () async {
        final late = await loans.insert(_loan(borrowerId: person, due: '2020-01-01'));
        await loans.insertPayment(LoanPayment(loanId: late, amount: 5000000, paidDate: today));
        expect((await loans.getById(late))!.status, 'paid');
        final ok = await loans.insert(_loan(borrowerId: person));
        await loans.insertPayment(LoanPayment(loanId: ok, amount: 1, paidDate: today));
        expect((await loans.getById(ok))!.status, 'partial');
      });

      test('checkAndMarkOverdue đổi cả unpaid và partial quá hạn, không đụng paid/chưa hạn',
          () async {
        final unpaid = await addLoan(db, borrowerId: person, amount: 10, due: '2020-01-01');
        final partial = await addLoan(db,
            borrowerId: person, amount: 10, due: '2020-01-01', status: 'partial');
        final paid = await addLoan(db,
            borrowerId: person, amount: 10, due: '2020-01-01', status: 'paid');
        final future = await addLoan(db,
            borrowerId: person, amount: 10, due: '2099-01-01', status: 'partial');
        await loans.checkAndMarkOverdue();
        Future<Object?> status(int id) async =>
            (await db.query('loans', where: 'id = ?', whereArgs: [id])).single['status'];
        expect(await status(unpaid), 'overdue');
        expect(await status(partial), 'overdue');
        expect(await status(paid), 'paid');
        expect(await status(future), 'partial');
      });
    });
  });
}

Loan _loanWithId(int id, int borrowerId, {required double amount, required String loanDate}) => Loan(
      id: id,
      borrowerId: borrowerId,
      amount: amount,
      loanDate: loanDate,
      expectedReturnDate: '2099-01-01',
      createdAt: 'c',
      updatedAt: 'u',
    );
