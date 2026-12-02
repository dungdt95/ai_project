import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/core/utils/budget_level.dart';
import 'package:quanlychitieu/data/models/transaction.dart';
import 'package:quanlychitieu/data/repositories/budget_repository.dart';
import 'package:quanlychitieu/data/repositories/category_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import '../helpers/seed.dart';
import '../helpers/test_db.dart';

void main() {
  late Database db;
  late BudgetRepository repo;
  late int food, transport;
  final now = DateTime(2026, 5, 20);

  setUp(() async {
    db = await setUpAppDb();
    repo = BudgetRepository();
    food = await categoryId(db, 'Ăn uống', 'expense');
    transport = await categoryId(db, 'Đi lại', 'expense');
  });
  tearDown(tearDownAppDb);

  Transaction model(int id, double amount, int cat, String date, {String type = 'expense'}) =>
      Transaction(
        id: id,
        type: type,
        amount: amount,
        categoryId: cat,
        date: date,
        createdAt: '',
        updatedAt: '',
      );

  Future<Transaction> spend(double amount, {int? cat, String date = '2026-05-10'}) async {
    final c = cat ?? food;
    final id = await addTx(db, type: 'expense', amount: amount, date: date, categoryId: c);
    return model(id, amount, c, date);
  }

  test('upsert: mỗi danh mục và ngân sách tổng chỉ có một dòng', () async {
    await repo.upsert(food, 3e6);
    await repo.upsert(food, 4e6);
    await repo.upsert(null, 10e6);
    await repo.upsert(null, 12e6);
    final rows = await repo.statusForMonth(2026, 5);
    expect(rows.length, 2);
    expect(rows.first.isTotal, isTrue); // ngân sách tổng đứng đầu
    expect(rows.first.budget.amount, 12e6);
    expect(rows.last.budget.amount, 4e6);
  });

  test('delete xóa ngân sách', () async {
    await repo.upsert(food, 3e6);
    final id = (await repo.statusForMonth(2026, 5)).single.budget.id!;
    await repo.delete(id);
    expect(await repo.statusForMonth(2026, 5), isEmpty);
  });

  test('Ăn uống 3tr, chi 2,6tr (gồm tín dụng) → vàng; tổng gồm mọi danh mục', () async {
    await repo.upsert(food, 3e6);
    await repo.upsert(null, 10e6);
    await addTx(db, type: 'expense', amount: 1.6e6, date: '2026-05-02', categoryId: food);
    await addTx(db,
        type: 'expense',
        amount: 1e6,
        date: '2026-05-03',
        categoryId: food,
        paymentMethod: 'credit');
    await addTx(db, type: 'expense', amount: 500e3, date: '2026-05-04', categoryId: transport);
    final list = await repo.statusForMonth(2026, 5);
    final total = list.firstWhere((s) => s.isTotal);
    final foodStatus = list.firstWhere((s) => !s.isTotal);
    expect(foodStatus.spent, 2.6e6);
    expect(foodStatus.level, BudgetLevel.warning);
    expect(foodStatus.ratio, closeTo(0.8667, 0.001));
    expect(total.spent, 3.1e6);
    expect(total.level, BudgetLevel.ok);
  });

  test('transfer, thu nhập và tháng khác không tính vào mức dùng', () async {
    await repo.upsert(null, 5e6);
    final transferCat = (await CategoryRepository().getTransfer())!.id!;
    await addTx(db,
        type: 'transfer',
        amount: 2e6,
        date: '2026-05-05',
        categoryId: transferCat,
        walletId: await walletOfType(db, 'bank'),
        targetWalletId: await walletOfType(db, 'credit'));
    await addTx(db, type: 'income', amount: 9e6, date: '2026-05-05');
    await addTx(db, type: 'expense', amount: 7e5, date: '2026-04-30', categoryId: food);
    await addTx(db, type: 'expense', amount: 7e5, date: '2026-06-01', categoryId: food);
    await addTx(db, type: 'expense', amount: 3e5, date: '2026-05-31', categoryId: food);
    expect((await repo.statusForMonth(2026, 5)).single.spent, 3e5);
  });

  group('alertsAfterSave', () {
    test('báo 80% khi vừa vượt qua, rồi 100%, sau đó im lặng', () async {
      await repo.upsert(food, 1e6);
      await spend(700e3);
      final a = await spend(150e3);
      var alerts = await repo.alertsAfterSave(a, now: now);
      expect(alerts.single.level, BudgetLevel.warning);
      expect(alerts.single.message, contains('85%'));

      final b = await spend(200e3);
      alerts = await repo.alertsAfterSave(b, now: now);
      expect(alerts.single.level, BudgetLevel.over);

      final c = await spend(10e3);
      expect(await repo.alertsAfterSave(c, now: now), isEmpty);
    });

    test('sửa khoản chi cũ không đổi số tiền → không báo lại; tăng tiền vượt ngưỡng → báo',
        () async {
      await repo.upsert(food, 1e6);
      await spend(700e3);
      final t = await spend(500e3); // đã vượt 100% từ trước
      expect(await repo.alertsAfterSave(t, previous: t, now: now), isEmpty);

      await repo.upsert(food, 2e6); // 1,2tr / 2tr = 60%
      final bigger = Transaction(
          id: t.id,
          type: t.type,
          amount: 1e6,
          categoryId: t.categoryId,
          date: t.date,
          createdAt: t.createdAt,
          updatedAt: 'u2');
      await db.update('transactions', {'amount': 1e6}, where: 'id = ?', whereArgs: [t.id]);
      final alerts = await repo.alertsAfterSave(bigger, previous: t, now: now);
      expect(alerts.single.level, BudgetLevel.warning); // 1,2tr → 1,7tr = 85%
    });

    test('qua cả hai ngưỡng cùng lúc → chỉ báo 100%', () async {
      await repo.upsert(food, 1e6);
      final t = await spend(1.1e6);
      final alerts = await repo.alertsAfterSave(t, now: now);
      expect(alerts.single.level, BudgetLevel.over);
    });

    test('xét cả ngân sách tổng lẫn danh mục', () async {
      await repo.upsert(food, 1e6);
      await repo.upsert(null, 1.2e6);
      await spend(200e3, cat: transport);
      final t = await spend(900e3);
      final alerts = await repo.alertsAfterSave(t, now: now);
      expect(alerts.length, 2);
      expect(alerts.map((a) => a.status.title).toSet(), {'Tổng chi tiêu tháng', 'Ăn uống'});
    });

    test('danh mục không có ngân sách riêng chỉ ảnh hưởng ngân sách tổng', () async {
      await repo.upsert(food, 100e3);
      final t = await spend(500e3, cat: transport);
      expect(await repo.alertsAfterSave(t, now: now), isEmpty);
    });

    test('giao dịch tháng khác, thu nhập không báo', () async {
      await repo.upsert(food, 1e6);
      final old = await spend(2e6, date: '2026-04-15');
      expect(await repo.alertsAfterSave(old, now: now), isEmpty);
      final inc = await spend(2e6);
      expect(
          await repo.alertsAfterSave(model(inc.id!, 2e6, food, '2026-05-10', type: 'income'),
              now: now),
          isEmpty);
    });

    test('sửa giao dịch: trước = tổng không tính giao dịch cũ', () async {
      await repo.upsert(food, 1e6);
      await spend(700e3);
      final id =
          await addTx(db, type: 'expense', amount: 100e3, date: '2026-05-11', categoryId: food);
      // Sửa 100k → 400k: phần còn lại 700k (< 80%), sau khi sửa 1,1tr (>= 100%).
      await db.update('transactions', {'amount': 400e3}, where: 'id = ?', whereArgs: [id]);
      final alerts = await repo.alertsAfterSave(model(id, 400e3, food, '2026-05-11'), now: now);
      expect(alerts.single.level, BudgetLevel.over);
    });
  });
}
