import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/models/recurring_transaction.dart';
import 'package:quanlychitieu/data/repositories/category_repository.dart';
import 'package:quanlychitieu/data/repositories/recurring_repository.dart';
import 'package:quanlychitieu/services/recurring_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import '../helpers/seed.dart';
import '../helpers/test_db.dart';

void main() {
  late Database db;
  late RecurringRepository repo;
  late RecurringService service;
  late int rent, salary;

  setUp(() async {
    db = await setUpAppDb();
    repo = RecurringRepository();
    service = RecurringService();
    rent = await categoryId(db, 'Hóa đơn', 'expense');
    salary = await categoryId(db, 'Lương', 'income');
  });
  tearDown(tearDownAppDb);

  RecurringTransaction template({
    String type = 'expense',
    double amount = 1e6,
    int? category,
    int? walletId,
    String frequency = 'monthly',
    int day = 31,
    String start = '2026-01-31',
    bool auto = true,
    bool active = true,
  }) =>
      RecurringTransaction(
        type: type,
        amount: amount,
        categoryId: category ?? (type == 'income' ? salary : rent),
        walletId: walletId,
        frequency: frequency,
        dayOfPeriod: day,
        startDate: start,
        nextDate: start,
        autoCreate: auto,
        isActive: active,
        createdAt: '2026-01-01T00:00:00.000',
      );

  Future<List<Map<String, Object?>>> txs() =>
      db.query('transactions', orderBy: 'date, id');

  Future<String> nextDate(int id) async => (await db.query('recurring_transactions',
          where: 'id = ?', whereArgs: [id]))
      .first['next_date'] as String;

  test('insert tính next_date từ lịch', () async {
    final id = await repo.insert(template(day: 15, start: '2026-05-16'));
    expect(await nextDate(id), '2026-06-15');
  });

  test('tự động: tạo đủ các kỳ đã lỡ, ngày 31 không bị trôi, chạy lại không tạo trùng', () async {
    final id = await repo.insert(template());
    final today = DateTime(2026, 3, 31);

    final first = await service.collectDue(today);
    expect(first.created, 3);
    expect(first.pending, isEmpty);
    expect((await txs()).map((t) => t['date']), ['2026-01-31', '2026-02-28', '2026-03-31']);
    expect(await nextDate(id), '2026-04-30');

    final second = await service.collectDue(today);
    expect(second.created, 0);
    expect((await txs()).length, 3);
  });

  test('chưa đến hạn thì không tạo', () async {
    await repo.insert(template(start: '2026-06-15', day: 15));
    final r = await service.collectDue(DateTime(2026, 5, 20));
    expect(r.created, 0);
    expect(await txs(), isEmpty);
  });

  test('ví mặc định khi mẫu không chỉ định; payment_method suy ra từ loại ví', () async {
    await repo.insert(template(start: '2026-05-10', day: 10));
    await repo.insert(template(
        start: '2026-05-10', day: 10, walletId: await walletOfType(db, 'bank')));
    await repo.insert(template(
        start: '2026-05-10', day: 10, walletId: await walletOfType(db, 'credit')));
    await service.collectDue(DateTime(2026, 5, 10));
    final rows = await txs();
    expect(rows.length, 3);
    expect(rows[0]['wallet_id'], await walletOfType(db, 'cash'));
    expect(rows[0]['payment_method'], 'cash');
    expect(rows[1]['wallet_id'], await walletOfType(db, 'bank'));
    expect(rows[1]['payment_method'], 'qr');
    expect(rows[2]['wallet_id'], await walletOfType(db, 'credit'));
    expect(rows[2]['payment_method'], 'credit');
    expect(rows[0]['type'], 'expense');
    expect(rows[0]['amount'], 1e6);
  });

  test('mẫu thu nhập tạo giao dịch income', () async {
    await repo.insert(template(type: 'income', amount: 20e6, start: '2026-05-05', day: 5));
    await service.collectDue(DateTime(2026, 5, 6));
    final t = (await txs()).single;
    expect(t['type'], 'income');
    expect(t['category_id'], salary);
  });

  test('tối đa 12 kỳ mỗi lần; phần còn lại xử lý ở lần sau', () async {
    final id = await repo.insert(template(frequency: 'weekly', day: 1, start: '2025-01-06'));
    final today = DateTime(2026, 5, 20);
    expect((await service.collectDue(today)).created, 12);
    expect(await nextDate(id), '2025-03-31');
    expect((await service.collectDue(today)).created, 12);
    expect((await txs()).length, 24);
  });

  test('tạm dừng thì không chạy; bật lại không bù các kỳ đã qua', () async {
    final id = await repo.insert(template(active: false, day: 10, start: '2026-01-10'));
    expect((await service.collectDue(DateTime(2026, 5, 20))).created, 0);
    await repo.setActive(id, true, today: DateTime(2026, 5, 20));
    expect(await nextDate(id), '2026-06-10');
    expect((await service.collectDue(DateTime(2026, 5, 20))).created, 0);
  });

  group('mẫu thủ công', () {
    test('collectDue không tạo giao dịch, trả các kỳ chờ xác nhận', () async {
      await repo.insert(template(auto: false));
      final r = await service.collectDue(DateTime(2026, 3, 31));
      expect(r.created, 0);
      expect(r.pending.map((o) => o.dueDate), ['2026-01-31', '2026-02-28', '2026-03-31']);
      expect(await txs(), isEmpty);
    });

    test('Tạo và Bỏ qua đều đẩy next_date; bấm lại cùng kỳ không tạo trùng', () async {
      final id = await repo.insert(template(auto: false));
      final today = DateTime(2026, 3, 31);
      var pending = (await service.collectDue(today)).pending;

      expect(await service.confirm(pending[0]), isTrue);
      expect(await service.confirm(pending[0]), isFalse); // bấm lần hai
      expect((await txs()).length, 1);
      expect(await nextDate(id), '2026-02-28');

      expect(await service.skip(pending[1]), isTrue);
      expect(await service.skip(pending[1]), isFalse);
      expect((await txs()).length, 1);
      expect(await nextDate(id), '2026-03-31');

      pending = await service.pendingManual(today);
      expect(pending.single.dueDate, '2026-03-31');
      expect(await service.confirm(pending.single), isTrue);
      expect((await txs()).map((t) => t['date']), ['2026-01-31', '2026-03-31']);
      expect(await service.pendingManual(today), isEmpty);
    });

    test('kỳ không phải kỳ kế tiếp thì bị từ chối', () async {
      await repo.insert(template(auto: false));
      final pending = (await service.collectDue(DateTime(2026, 3, 31))).pending;
      expect(await service.confirm(pending[2]), isFalse);
      expect(await txs(), isEmpty);
    });

    test('mẫu đã xóa hoặc tắt thì xác nhận trả false', () async {
      final id = await repo.insert(template(auto: false));
      final pending = (await service.collectDue(DateTime(2026, 3, 31))).pending;
      await repo.setActive(id, false);
      expect(await service.confirm(pending.first), isFalse);
      await repo.delete(id);
      expect(await service.skip(pending.first), isFalse);
    });

    test('tối đa 12 kỳ hiển thị mỗi mẫu', () async {
      await repo.insert(template(auto: false, frequency: 'weekly', day: 1, start: '2025-01-06'));
      expect((await service.pendingManual(DateTime(2026, 5, 20))).length, 12);
    });
  });

  group('update', () {
    test('đổi lịch thì tính lại next_date từ hôm nay; không đổi lịch thì giữ nguyên', () async {
      final id = await repo.insert(template(day: 10, start: '2026-01-10'));
      await service.collectDue(DateTime(2026, 2, 10)); // next = 2026-03-10
      final current = (await repo.getAll()).single;

      await repo.update(
        RecurringTransaction(
          id: id,
          type: current.type,
          amount: 2e6,
          categoryId: current.categoryId,
          walletId: current.walletId,
          frequency: current.frequency,
          dayOfPeriod: current.dayOfPeriod,
          startDate: current.startDate,
          nextDate: '1999-01-01',
          autoCreate: current.autoCreate,
          createdAt: current.createdAt,
        ),
        today: DateTime(2026, 5, 20),
      );
      expect(await nextDate(id), '2026-03-10');
      expect((await repo.getAll()).single.amount, 2e6);

      await repo.update(
        RecurringTransaction(
          id: id,
          type: current.type,
          amount: 2e6,
          categoryId: current.categoryId,
          walletId: current.walletId,
          frequency: 'monthly',
          dayOfPeriod: 25,
          startDate: current.startDate,
          nextDate: current.nextDate,
          autoCreate: current.autoCreate,
          createdAt: current.createdAt,
        ),
        today: DateTime(2026, 5, 20),
      );
      expect(await nextDate(id), '2026-05-25');
    });

    test('đổi lịch đúng ngày đến hạn đã tạo giao dịch thì không tạo trùng', () async {
      final id = await repo.insert(template(day: 3, start: '2026-11-03'));
      final today = DateTime(2026, 12, 3);
      expect((await service.collectDue(today)).created, 2); // 03/11 và 03/12
      final current = (await repo.getAll()).single;

      await repo.update(
        RecurringTransaction(
          id: id,
          type: current.type,
          amount: current.amount,
          categoryId: current.categoryId,
          walletId: current.walletId,
          frequency: current.frequency,
          dayOfPeriod: current.dayOfPeriod,
          startDate: '2026-10-03',
          nextDate: current.nextDate,
          autoCreate: current.autoCreate,
          createdAt: current.createdAt,
        ),
        today: today,
      );
      expect(await nextDate(id), '2027-01-03');
      expect((await service.collectDue(today)).created, 0);
      expect((await txs()).length, 2);
    });
  });

  test('xóa danh mục đang dùng bởi mẫu định kỳ bị chặn', () async {
    await db.insert('categories',
        {'name': 'Tiền nhà', 'type': 'expense', 'icon': 'home', 'color': '#000000', 'is_default': 0});
    final cat = await categoryId(db, 'Tiền nhà', 'expense');
    await repo.insert(template(category: cat));
    final used = await CategoryRepository().deleteIfUnused(cat);
    expect(used, 1);
  });
}
