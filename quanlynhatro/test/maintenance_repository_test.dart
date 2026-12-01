import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/expense.dart';
import 'package:quanlynhatro/models/maintenance_log.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/models/room_asset.dart';
import 'package:quanlynhatro/providers/app_state.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

void main() {
  late Database db;
  late AppState app;
  late Room room;

  setUpAll(initFfi);

  setUp(() async {
    db = await DatabaseHelper.openWithFactory(
        databaseFactory, inMemoryDatabasePath);
    DatabaseHelper.instance.setDatabaseForTest(db);
    await db.insert('locations', {'name': 'Loc 1'});
    await db.insert('locations', {'name': 'Loc 2'});
    app = AppState();
    await app.loadAll();
    final id = await app.roomRepo
        .insert(Room(locationId: 2, roomNumber: '201', baseRent: 3000000));
    room = (await app.roomRepo.getById(id))!;
  });

  tearDown(() async {
    DatabaseHelper.instance.setDatabaseForTest(null);
    await db.close();
  });

  test('tài sản: thêm / sửa / xóa theo phòng', () async {
    final repo = app.assetRepo;
    final id = await repo.insert(
        RoomAsset(roomId: room.id!, name: 'Điều hòa', quantity: 1));
    await repo.insert(const RoomAsset(roomId: 999, name: 'Của phòng khác'));
    var list = await repo.listByRoom(room.id!);
    expect(list.length, 1);
    expect(list.single.name, 'Điều hòa');

    await repo.update(list.single
        .copyWith(quantity: 2, condition: AssetCondition.broken, notes: 'Vỡ'));
    list = await repo.listByRoom(room.id!);
    expect(list.single.quantity, 2);
    expect(list.single.condition, AssetCondition.broken);
    expect(list.single.notes, 'Vỡ');

    await repo.delete(id);
    expect(await repo.listByRoom(room.id!), isEmpty);
  });

  Future<MaintenanceLog> addDone({int cost = 250000}) async {
    final log = MaintenanceLog(
      roomId: room.id!,
      title: 'Thay vòi nước',
      status: MaintenanceStatus.done,
      cost: cost,
      reportedAt: DateTime(2026, 10, 28),
      resolvedAt: DateTime(2026, 11, 3),
    );
    final id = await app.maintenanceRepo.insert(log);
    return log.copyWith(id: id);
  }

  test('bảo trì: thêm / sửa / liệt kê', () async {
    final repo = app.maintenanceRepo;
    final id = await repo.insert(MaintenanceLog(
        roomId: room.id!, title: 'Mất điện', reportedAt: DateTime(2026, 11, 1)));
    var got = (await repo.getById(id))!;
    expect(got.status, MaintenanceStatus.open);
    await repo.update(got.copyWith(status: MaintenanceStatus.inProgress), room);
    got = (await repo.getById(id))!;
    expect(got.status, MaintenanceStatus.inProgress);
    expect((await repo.listByRoom(room.id!)).length, 1);
    // Không có expense liên kết -> không tạo gì.
    expect(await db.query('expenses'), isEmpty);
  });

  test('tạo khoản chi Sửa chữa từ log đã xong và lưu expense_id', () async {
    final log = await addDone();
    final eid = await app.maintenanceRepo.createExpenseFor(log, room);
    expect(eid, isNotNull);

    final e = (await app.expenseRepo.getById(eid!))!;
    expect(e.category, ExpenseCategory.repair);
    expect(e.locationId, 2);
    expect(e.month, 11);
    expect(e.year, 2026);
    expect(e.amount, 250000);
    expect(e.title, 'Sửa chữa phòng 201: Thay vòi nước');
    expect(e.expenseDate, DateTime(2026, 11, 3));

    final saved = (await app.maintenanceRepo.getById(log.id!))!;
    expect(saved.expenseId, eid);

    // Gọi lại khi đã có khoản chi -> không tạo trùng.
    expect(await app.maintenanceRepo.createExpenseFor(saved, room), isNull);
    expect((await db.query('expenses')).length, 1);
  });

  test('sửa chi phí về 0 (bảo hành) -> xóa khoản chi liên kết, lợi nhuận không còn tính', () async {
    final log = await addDone();
    final eid = (await app.maintenanceRepo.createExpenseFor(log, room))!;
    final linked = (await app.maintenanceRepo.getById(log.id!))!;
    await app.maintenanceRepo.update(linked.copyWith(cost: 0), room);
    expect(await app.expenseRepo.getById(eid), isNull);
    expect((await app.maintenanceRepo.getById(log.id!))!.expenseId, isNull);
  });

  test('không tạo khoản chi khi chi phí = 0', () async {
    final log = await addDone(cost: 0);
    expect(await app.maintenanceRepo.createExpenseFor(log, room), isNull);
    expect(await db.query('expenses'), isEmpty);
  });

  test('sửa chi phí/ngày xong -> cập nhật khoản chi liên kết', () async {
    final log = await addDone();
    await app.maintenanceRepo.createExpenseFor(log, room);
    final linked = (await app.maintenanceRepo.getById(log.id!))!;

    await app.maintenanceRepo.update(
        linked.copyWith(cost: 400000, resolvedAt: DateTime(2026, 12, 2)), room);
    final e = (await app.expenseRepo.getById(linked.expenseId!))!;
    expect(e.amount, 400000);
    expect(e.month, 12);
    expect(e.year, 2026);
    expect(e.category, ExpenseCategory.repair);
    expect((await db.query('expenses')).length, 1);
  });

  test('khoản chi liên kết đã bị xóa -> gỡ expense_id khi lưu log', () async {
    final log = await addDone();
    final eid = (await app.maintenanceRepo.createExpenseFor(log, room))!;
    await app.expenseRepo.delete(eid);
    final linked = (await app.maintenanceRepo.getById(log.id!))!;
    await app.maintenanceRepo.update(linked.copyWith(cost: 1), room);
    expect((await app.maintenanceRepo.getById(log.id!))!.expenseId, isNull);
  });

  test('xóa log: giữ hoặc xóa khoản chi liên kết theo lựa chọn', () async {
    final a = await addDone();
    final ea = (await app.maintenanceRepo.createExpenseFor(a, room))!;
    await app.maintenanceRepo.delete(a.id!, deleteExpense: false);
    expect(await app.maintenanceRepo.getById(a.id!), isNull);
    expect(await app.expenseRepo.getById(ea), isNotNull);

    final b = await addDone();
    final eb = (await app.maintenanceRepo.createExpenseFor(b, room))!;
    await app.maintenanceRepo.delete(b.id!, deleteExpense: true);
    expect(await app.maintenanceRepo.getById(b.id!), isNull);
    expect(await app.expenseRepo.getById(eb), isNull);
    expect(await app.expenseRepo.getById(ea), isNotNull);
  });
}
