import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/repositories/category_repository.dart';
import 'package:quanlychitieu/data/repositories/deposit_repository.dart';
import 'package:quanlychitieu/data/repositories/loan_repository.dart';
import 'package:quanlychitieu/data/repositories/transaction_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../helpers/seed.dart';
import '../helpers/test_db.dart';

void main() {
  late Database db;

  setUp(() async {
    db = await setUpAppDb();
  });
  tearDown(tearDownAppDb);

  test('getDailyTotals: gộp theo ngày, không gồm transfer và tháng khác', () async {
    final transferCat = (await CategoryRepository().getTransfer())!.id!;
    await addTx(db, type: 'income', amount: 10e6, date: '2026-05-05');
    await addTx(db, type: 'expense', amount: 200e3, date: '2026-05-05');
    await addTx(db, type: 'expense', amount: 300e3, date: '2026-05-05', paymentMethod: 'credit');
    await addTx(db, type: 'expense', amount: 50e3, date: '2026-05-31');
    await addTx(db,
        type: 'transfer',
        amount: 5e6,
        date: '2026-05-06',
        categoryId: transferCat,
        walletId: await walletOfType(db, 'bank'),
        targetWalletId: await walletOfType(db, 'credit'));
    await addTx(db, type: 'expense', amount: 9e6, date: '2026-04-30');
    await addTx(db, type: 'expense', amount: 9e6, date: '2026-06-01');

    final totals = await TransactionRepository().getDailyTotals(2026, 5);
    expect(totals.keys.toSet(), {'2026-05-05', '2026-05-31'});
    expect(totals['2026-05-05']!.income, 10e6);
    expect(totals['2026-05-05']!.expense, 500e3);
    expect(totals['2026-05-31']!.income, 0);
    expect(totals['2026-05-31']!.expense, 50e3);
  });

  test('getDailyTotals: tháng không có giao dịch → rỗng', () async {
    expect(await TransactionRepository().getDailyTotals(2026, 2), isEmpty);
  });

  test('sổ đáo hạn trong tháng: chỉ sổ active', () async {
    await addDeposit(db, amount: 100e6, due: '2026-05-15');
    await addDeposit(db, amount: 50e6, due: '2026-05-31');
    await addDeposit(db, amount: 1e6, due: '2026-05-20', status: 'closed');
    await addDeposit(db, amount: 1e6, due: '2026-06-01');
    final list = await DepositRepository().getDueInMonth(2026, 5);
    expect(list.map((d) => d.dueDate), ['2026-05-15', '2026-05-31']);
  });

  test('khoản vay đến hạn trong tháng: bỏ khoản đã trả đủ, còn lại tính theo số chưa trả',
      () async {
    final borrower = await addBorrower(db);
    final open = await addLoan(db, borrowerId: borrower, amount: 5e6, due: '2026-05-10');
    await addPayment(db, open, 2e6);
    await addLoan(db, borrowerId: borrower, amount: 3e6, due: '2026-05-12', status: 'paid');
    await addLoan(db, borrowerId: borrower, amount: 1e6, due: '2026-06-01');
    final list = await LoanRepository().getDueInMonth(2026, 5);
    expect(list.length, 1);
    expect(list.single.remaining, 3e6);
    expect(list.single.borrower?.name, 'An');
  });
}
