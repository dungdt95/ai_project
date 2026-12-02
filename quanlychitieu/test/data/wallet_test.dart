import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/models/category.dart';
import 'package:quanlychitieu/data/models/transaction.dart';
import 'package:quanlychitieu/data/models/transaction_filter.dart';
import 'package:quanlychitieu/data/models/wallet.dart';
import 'package:quanlychitieu/data/repositories/category_repository.dart';
import 'package:quanlychitieu/data/repositories/finance_summary_repository.dart';
import 'package:quanlychitieu/data/repositories/transaction_repository.dart';
import 'package:quanlychitieu/data/repositories/wallet_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import '../helpers/seed.dart';
import '../helpers/test_db.dart';

void main() {
  late Database db;
  late WalletRepository wallets;
  late int cash, bank, credit, transferCat;

  setUp(() async {
    db = await setUpAppDb();
    wallets = WalletRepository();
    cash = await walletOfType(db, 'cash');
    bank = await walletOfType(db, 'bank');
    credit = await walletOfType(db, 'credit');
    transferCat = (await CategoryRepository().getTransfer())!.id!;
  });
  tearDown(tearDownAppDb);

  Future<Map<int, double>> balances({String? upTo}) async => {
        for (final b in await wallets.balances(upTo: upTo)) b.wallet.id!: b.balance,
      };

  Future<int> transfer(int from, int to, double amount, {String date = '2026-05-10'}) => addTx(db,
      type: 'transfer',
      amount: amount,
      date: date,
      categoryId: transferCat,
      walletId: from,
      targetWalletId: to);

  group('WalletRepository.balances', () {
    test('= số dư ban đầu + thu − chi − chuyển đi + chuyển đến', () async {
      await db.update('wallets', {'initial_balance': 1000.0}, where: 'id = ?', whereArgs: [cash]);
      await db.update('wallets', {'initial_balance': 500.0}, where: 'id = ?', whereArgs: [bank]);
      await addTx(db, type: 'income', amount: 300, date: '2026-05-01', walletId: cash);
      await addTx(db, type: 'expense', amount: 100, date: '2026-05-02', walletId: cash);
      await addTx(db, type: 'expense', amount: 50, date: '2026-05-02', walletId: bank);
      await transfer(cash, bank, 200);
      final b = await balances(upTo: '2026-05-31');
      expect(b[cash], 1000 + 300 - 100 - 200);
      expect(b[bank], 500 - 50 + 200);
      expect(b[credit], 0);
    });

    test('chỉ tính giao dịch đến hết ngày chốt', () async {
      await addTx(db, type: 'income', amount: 100, date: '2026-05-01', walletId: cash);
      await addTx(db, type: 'income', amount: 900, date: '2026-06-01', walletId: cash);
      await transfer(cash, bank, 40, date: '2026-06-02');
      expect((await balances(upTo: '2026-05-31'))[cash], 100);
      expect((await balances(upTo: '2026-06-30'))[cash], 100 + 900 - 40);
      expect((await balances(upTo: '2026-05-31'))[bank], 0);
    });

    test('trả về mọi ví kể cả đã lưu trữ, theo thứ tự hiển thị', () async {
      await wallets.setArchived(bank, true);
      final list = await wallets.balances();
      expect(list.map((b) => b.wallet.id), [cash, bank, credit]);
      expect(list[1].wallet.isArchived, isTrue);
    });

    test('ví credit: dư nợ và hạn mức còn lại', () async {
      await db.update('wallets', {'credit_limit': 10000000.0, 'initial_balance': -1000000.0},
          where: 'id = ?', whereArgs: [credit]);
      await addTx(db, type: 'expense', amount: 2000000, date: '2026-05-03', walletId: credit);
      final c = (await wallets.balances(upTo: '2026-05-31')).firstWhere((b) => b.wallet.id == credit);
      expect(c.balance, -3000000);
      expect(c.debt, 3000000);
      expect(c.availableCredit, 7000000);
      final cashBalance = (await wallets.balances()).firstWhere((b) => b.wallet.id == cash);
      expect(cashBalance.availableCredit, isNull);
    });
  });

  group('Kịch bản thẻ tín dụng (checklist)', () {
    test('quẹt thẻ 2tr → dư nợ 2tr; chuyển 2tr TK → thẻ → dư nợ 0; thu/chi tháng không đổi', () async {
      final summary = FinanceSummaryRepository();
      await addTx(db, type: 'income', amount: 10000000, date: '2026-05-01', walletId: bank,
          paymentMethod: 'qr');

      await addTx(db, type: 'expense', amount: 2000000, date: '2026-05-05', walletId: credit,
          paymentMethod: 'credit');
      var worth = await summary.netWorth(today: '2026-05-31');
      expect(worth.creditDebt, 2000000);
      expect(worth.cash, 10000000);
      expect(worth.total, 8000000);
      final before = await summary.periodSummary('2026-05-01', '2026-05-31');
      expect(before.income, 10000000);
      expect(before.expense, 2000000);
      expect(before.creditExpense, 2000000);

      await transfer(bank, credit, 2000000, date: '2026-05-20');
      worth = await summary.netWorth(today: '2026-05-31');
      expect(worth.creditDebt, 0);
      expect(worth.cash, 8000000);
      expect(worth.total, 8000000); // trả nợ thẻ không làm đổi tài sản ròng
      final after = await summary.periodSummary('2026-05-01', '2026-05-31');
      expect(after.income, before.income);
      expect(after.expense, before.expense);
      expect(after.creditExpense, before.creditExpense);
    });

    test('trả dư thẻ → dư nợ âm, không bị kẹp về 0', () async {
      await addTx(db, type: 'income', amount: 5000000, date: '2026-05-01', walletId: bank);
      await addTx(db, type: 'expense', amount: 1000000, date: '2026-05-02', walletId: credit);
      await transfer(bank, credit, 3000000);
      final worth = await FinanceSummaryRepository().netWorth(today: '2026-05-31');
      expect(worth.creditDebt, -2000000);
      expect(worth.cash, 2000000);
      expect(worth.total, 4000000);
    });

    test('netWorth liệt kê ví, ví lưu trữ vẫn được tính', () async {
      await addTx(db, type: 'income', amount: 700, date: '2026-05-01', walletId: bank);
      await wallets.setArchived(bank, true);
      final worth = await FinanceSummaryRepository().netWorth(today: '2026-05-31');
      expect(worth.cash, 700);
      expect(worth.wallets, hasLength(3));
    });

    test('giao dịch ngày tương lai không vào netWorth', () async {
      await addTx(db, type: 'income', amount: 100, date: '2026-05-01', walletId: cash);
      await addTx(db, type: 'income', amount: 999, date: '2026-07-01', walletId: cash);
      expect((await FinanceSummaryRepository().netWorth(today: '2026-05-31')).cash, 100);
    });
  });

  group('transfer không lọt vào thu/chi/biểu đồ', () {
    setUp(() async {
      await addTx(db, type: 'income', amount: 1000, date: '2026-05-01', walletId: bank);
      await addTx(db, type: 'expense', amount: 300, date: '2026-05-02', walletId: cash);
      await transfer(bank, cash, 777);
    });

    test('periodSummary', () async {
      final p = await FinanceSummaryRepository().periodSummary('2026-05-01', '2026-05-31');
      expect(p.income, 1000);
      expect(p.expense, 300);
    });

    test('getCategoryTotals và getMonthlyTotals', () async {
      final repo = TransactionRepository();
      expect(await repo.getCategoryTotals('transfer', '2026-05-01', '2026-05-31'), isEmpty);
      final cats = await repo.getCategoryTotals('expense', '2026-05-01', '2026-05-31');
      expect(cats.fold<num>(0, (s, c) => s + (c['total'] as num)), 300);
      final months = await repo.getMonthlyTotals(2, now: DateTime(2026, 5, 31));
      expect(months, hasLength(1));
      expect(months.single['income'], 1000);
      expect(months.single['expense'], 300);
    });

    test('một tháng chỉ có chuyển tiền không sinh dòng thu/chi', () async {
      await transfer(cash, bank, 5, date: '2026-04-15');
      final months = await TransactionRepository().getMonthlyTotals(3, now: DateTime(2026, 5, 31));
      expect(months.map((m) => m['month']), ['2026-05']);
    });
  });

  group('TransactionRepository: chuyển tiền và lọc theo ví', () {
    late TransactionRepository repo;
    setUp(() => repo = TransactionRepository());

    Transaction tx({int? from, int? to, double amount = 100}) => Transaction(
        type: 'transfer',
        amount: amount,
        categoryId: transferCat,
        date: '2026-05-01',
        walletId: from,
        targetWalletId: to,
        createdAt: 'c',
        updatedAt: 'u');

    test('từ chối ví nguồn = ví đích, thiếu một phía, số tiền <= 0', () async {
      expect(() => repo.insert(tx(from: cash, to: cash)), throwsA(isA<TransactionException>()));
      expect(() => repo.insert(tx(from: cash)), throwsA(isA<TransactionException>()));
      expect(() => repo.insert(tx(to: cash)), throwsA(isA<TransactionException>()));
      expect(() => repo.insert(tx(from: cash, to: bank, amount: 0)),
          throwsA(isA<TransactionException>()));
      expect(() => repo.insert(tx(from: cash, to: bank, amount: -5)),
          throwsA(isA<TransactionException>()));
      expect(await db.query('transactions'), isEmpty);
    });

    test('update cũng kiểm tra ràng buộc', () async {
      final id = await repo.insert(tx(from: cash, to: bank));
      final bad = Transaction(
          id: id,
          type: 'transfer',
          amount: 10,
          categoryId: transferCat,
          date: '2026-05-01',
          walletId: bank,
          targetWalletId: bank,
          createdAt: 'c',
          updatedAt: 'u');
      expect(() => repo.update(bad), throwsA(isA<TransactionException>()));
      expect((await db.query('transactions')).single['wallet_id'], cash);
    });

    test('chuyển tiền hợp lệ lưu đủ hai ví và đọc lại kèm tên ví', () async {
      await repo.insert(tx(from: bank, to: credit));
      final t = (await repo.getAll(const TransactionFilter(type: 'transfer'))).single;
      expect(t.isTransfer, isTrue);
      expect(t.walletId, bank);
      expect(t.targetWalletId, credit);
      expect(t.walletName, 'Tài khoản ngân hàng');
      expect(t.targetWalletName, 'Thẻ tín dụng');
    });

    test('lọc theo walletId: giao dịch của ví và chuyển tiền ở cả hai phía', () async {
      await addTx(db, type: 'expense', amount: 1, date: '2026-05-01', walletId: cash);
      await addTx(db, type: 'expense', amount: 2, date: '2026-05-02', walletId: bank);
      await repo.insert(tx(from: bank, to: credit, amount: 3));
      List<double> amounts(List<Transaction> l) => l.map((t) => t.amount).toList()..sort();
      expect(amounts(await repo.getAll(TransactionFilter(walletId: cash))), [1]);
      expect(amounts(await repo.getAll(TransactionFilter(walletId: bank))), [2, 3]);
      expect(amounts(await repo.getAll(TransactionFilter(walletId: credit))), [3]);
      expect(amounts(await repo.getAll(TransactionFilter(walletId: bank, type: 'transfer'))), [3]);
    });

    test('lưu giao dịch thường ghi wallet_id và payment_method', () async {
      final id = await repo.insert(Transaction(
          type: 'expense',
          amount: 9,
          categoryId: await categoryId(db, 'Ăn uống', 'expense'),
          date: '2026-05-01',
          paymentMethod: 'credit',
          walletId: credit,
          createdAt: 'c',
          updatedAt: 'u'));
      final row = (await db.query('transactions', where: 'id = ?', whereArgs: [id])).single;
      expect(row['wallet_id'], credit);
      expect(row['payment_method'], 'credit');
      expect(row['target_wallet_id'], isNull);
    });
  });

  group('Danh mục hệ thống transfer', () {
    final repo = CategoryRepository();

    test('getAll (có hoặc không type) không trả transfer', () async {
      expect((await repo.getAll()).any((c) => c.type == 'transfer'), isFalse);
      expect(await repo.getAll(type: 'transfer'), isEmpty);
      expect(await repo.getAll(type: 'expense'), hasLength(8));
      expect(await repo.getAll(type: 'income'), hasLength(5));
    });

    test('không tạo, sửa, xóa được', () async {
      final t = (await repo.getTransfer())!;
      expect(t.name, 'Chuyển tiền');
      expect(
          () => repo.insert(
              const Category(name: 'X', type: 'transfer', icon: 'i', color: '#000000')),
          throwsArgumentError);
      await repo.update(t.copyWith(name: 'Đổi tên', type: 'expense'));
      final after = (await repo.getTransfer())!;
      expect(after.name, 'Chuyển tiền');
      expect(after.type, 'transfer');
      expect(await repo.deleteIfUnused(t.id!), 0);
      expect(await repo.getTransfer(), isNotNull);
    });
  });

  group('WalletRepository: thêm, sửa, mặc định, lưu trữ, xóa', () {
    Wallet newWallet(String name, {String type = 'bank', bool isDefault = false}) =>
        Wallet(name: name, type: type, isDefault: isDefault, createdAt: 'c');

    Future<List<int>> defaults() async => [
          for (final w in await wallets.getAll())
            if (w.isDefault) w.id!
        ];

    test('đặt mặc định: luôn đúng một ví', () async {
      expect(await defaults(), [cash]);
      await wallets.setDefault(bank);
      expect(await defaults(), [bank]);
      final id = await wallets.insert(newWallet('Momo', type: 'ewallet', isDefault: true));
      expect(await defaults(), [id]);
    });

    test('thêm ví không mặc định không đổi ví mặc định; ví mới xếp cuối', () async {
      final id = await wallets.insert(newWallet('Momo', type: 'ewallet'));
      expect(await defaults(), [cash]);
      expect((await wallets.getAll()).last.id, id);
    });

    test('sửa ví: đổi tên và hạn mức, không đổi loại', () async {
      final w = (await wallets.getById(credit))!;
      await wallets.update(Wallet(
          id: w.id,
          name: 'Visa',
          type: 'cash',
          initialBalance: -500,
          creditLimit: 9000,
          statementDay: 15,
          createdAt: 'x'));
      final after = (await wallets.getById(credit))!;
      expect(after.name, 'Visa');
      expect(after.type, 'credit');
      expect(after.creditLimit, 9000);
      expect(after.statementDay, 15);
      expect(after.initialBalance, -500);
      expect(after.createdAt, w.createdAt);
    });

    test('không lưu trữ ví mặc định; lưu trữ ví khác và bỏ lưu trữ được', () async {
      expect(() => wallets.setArchived(cash, true), throwsA(isA<WalletException>()));
      await wallets.setArchived(bank, true);
      expect((await wallets.getAll(includeArchived: false)).map((w) => w.id), [cash, credit]);
      await wallets.setArchived(bank, false);
      expect(await wallets.getAll(includeArchived: false), hasLength(3));
    });

    test('ví đã lưu trữ không đặt làm mặc định được', () async {
      await wallets.setArchived(bank, true);
      expect(() => wallets.setDefault(bank), throwsA(isA<WalletException>()));
      expect(await defaults(), [cash]);
    });

    test('không xóa ví có giao dịch (cả phía đích) hoặc ví mặc định; xóa được ví trống', () async {
      await addTx(db, type: 'expense', amount: 1, date: '2026-05-01', walletId: bank);
      await transfer(cash, credit, 5);
      expect(() => wallets.delete(bank), throwsA(isA<WalletException>()));
      expect(() => wallets.delete(credit), throwsA(isA<WalletException>()));
      expect(() => wallets.delete(cash), throwsA(isA<WalletException>()));
      final empty = await wallets.insert(newWallet('Trống'));
      await wallets.delete(empty);
      expect(await wallets.getById(empty), isNull);
      expect(await wallets.getAll(), hasLength(3));
    });

    test('không xóa ví đang được giao dịch định kỳ dùng', () async {
      final empty = await wallets.insert(newWallet('Trống'));
      await db.insert('recurring_transactions', {
        'type': 'expense',
        'amount': 1.0,
        'category_id': await categoryId(db, 'Ăn uống', 'expense'),
        'wallet_id': empty,
        'frequency': 'monthly',
        'day_of_period': 1,
        'start_date': '2026-01-01',
        'next_date': '2026-02-01',
        'created_at': 'x',
      });
      expect(() => wallets.delete(empty), throwsA(isA<WalletException>()));
    });

    test('loại ví → payment_method tương thích', () {
      expect(WalletTypes.paymentMethod('cash'), 'cash');
      expect(WalletTypes.paymentMethod('bank'), 'qr');
      expect(WalletTypes.paymentMethod('ewallet'), 'qr');
      expect(WalletTypes.paymentMethod('credit'), 'credit');
    });
  });
}
