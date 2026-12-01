import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/models/tenant.dart';
import 'package:quanlynhatro/providers/app_state.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

void main() {
  late Database db;
  late AppState app;

  setUpAll(initFfi);

  setUp(() async {
    db = await DatabaseHelper.openWithFactory(
        databaseFactory, inMemoryDatabasePath);
    DatabaseHelper.instance.setDatabaseForTest(db);
    await db.insert('locations', {'name': 'Loc 1', 'elec_price': 3500});
    app = AppState();
    await app.loadAll();
  });

  tearDown(() async {
    DatabaseHelper.instance.setDatabaseForTest(null);
    await db.close();
  });

  Future<int> addRoom(String status) => app.roomRepo.insert(Room(
      locationId: 1, roomNumber: '101', baseRent: 1000000, status: status));

  test('B3: checkInTenant -> phòng occupied, khách cũ rời đi', () async {
    final roomId = await addRoom('vacant');
    final old =
        await app.tenantRepo.insert(Tenant(roomId: roomId, fullName: 'Cũ'));
    await app.checkInTenant(Tenant(roomId: roomId, fullName: 'Mới'));

    expect((await app.roomRepo.getById(roomId))!.status, 'occupied');
    expect((await app.tenantRepo.getById(old))!.isCurrent, isFalse);
    expect((await app.tenantRepo.getCurrentByRoom(roomId))!.fullName, 'Mới');
  });

  test('B3: markTenantLeft -> isCurrent=false và phòng vacant', () async {
    final roomId = await addRoom('occupied');
    final tid =
        await app.tenantRepo.insert(Tenant(roomId: roomId, fullName: 'A'));
    await app.markTenantLeft((await app.tenantRepo.getById(tid))!);

    expect((await app.tenantRepo.getById(tid))!.isCurrent, isFalse);
    expect((await app.roomRepo.getById(roomId))!.status, 'vacant');
    expect(app.rooms.single.status, 'vacant');
  });

  test('B4: dataVersion tăng khi notifyDataChanged/reloadRooms/loadAll',
      () async {
    final v0 = app.dataVersion;
    app.notifyDataChanged();
    expect(app.dataVersion, v0 + 1);
    await app.reloadRooms();
    expect(app.dataVersion, v0 + 2);
    await app.loadAll();
    expect(app.dataVersion, v0 + 3);

    await db.insert('locations', {'name': 'Loc 2'});
    await app.reloadLocations();
    final v1 = app.dataVersion;
    await app.switchLocation(2);
    expect(app.dataVersion, v1 + 1);
  });

  test('B8: getById của invoice/tenant', () async {
    final roomId = await addRoom('occupied');
    final tid =
        await app.tenantRepo.insert(Tenant(roomId: roomId, fullName: 'A'));
    final iid = await app.invoiceRepo.insert(Invoice(
        roomId: roomId,
        tenantId: tid,
        month: 12,
        year: 2026,
        rentFee: 1000000));
    expect((await app.invoiceRepo.getById(iid))!.rentFee, 1000000);
    expect(await app.invoiceRepo.getById(9999), isNull);
    expect((await app.tenantRepo.getById(tid))!.fullName, 'A');
    expect(await app.tenantRepo.getById(9999), isNull);
  });

  test('B6: bỏ đánh dấu đã thu -> paid_date NULL trong DB', () async {
    final roomId = await addRoom('occupied');
    final inv = Invoice(roomId: roomId, month: 12, year: 2026, rentFee: 1);
    final iid = await app.invoiceRepo.insert(inv);
    final paid = (await app.invoiceRepo.getById(iid))!
        .copyWith(isPaid: true, paidDate: DateTime(2026, 12, 5));
    await app.invoiceRepo.update(paid);
    expect((await db.query('invoices')).single['paid_date'], isNotNull);

    await app.invoiceRepo
        .update(paid.copyWith(isPaid: false, clearPaidDate: true));
    final row = (await db.query('invoices')).single;
    expect(row['paid_date'], isNull);
    expect(row['is_paid'], 0);
  });
}
