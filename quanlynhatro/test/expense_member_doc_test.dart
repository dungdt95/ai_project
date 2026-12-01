import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/expense.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/models/room_member.dart';
import 'package:quanlynhatro/models/tenant.dart';
import 'package:quanlynhatro/providers/app_state.dart';
import 'package:quanlynhatro/repositories/tenant_repository.dart';
import 'package:quanlynhatro/services/doc_photo_service.dart';
import 'package:quanlynhatro/services/media_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

void main() {
  late Database db;
  late AppState app;
  late Directory tmp;
  late MediaStore store;
  late MediaStore savedInstance;

  setUpAll(initFfi);

  setUp(() async {
    db = await DatabaseHelper.openWithFactory(
        databaseFactory, inMemoryDatabasePath);
    DatabaseHelper.instance.setDatabaseForTest(db);
    await db.insert('locations', {'name': 'Loc 1'});
    await db.insert('locations', {'name': 'Loc 2'});
    app = AppState();
    await app.loadAll();
    tmp = makeTempDir();
    savedInstance = MediaStore.instance;
    store = MediaStore(root: tmp);
    MediaStore.instance = store;
  });

  tearDown(() async {
    MediaStore.instance = savedInstance;
    DatabaseHelper.instance.setDatabaseForTest(null);
    await db.close();
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  Expense e(int loc, int month, String cat, int amount, {String? receipt}) =>
      Expense(
          locationId: loc,
          month: month,
          year: 2026,
          category: cat,
          title: ExpenseCategory.label(cat),
          amount: amount,
          receiptImagePath: receipt);

  group('ExpenseRepository', () {
    test('CRUD và lọc theo địa điểm + tháng/năm', () async {
      final repo = app.expenseRepo;
      final a = await repo.insert(e(1, 12, ExpenseCategory.electricTotal, 3000000));
      await repo.insert(e(1, 12, ExpenseCategory.repair, 500000));
      await repo.insert(e(1, 11, ExpenseCategory.internet, 200000));
      await repo.insert(e(2, 12, ExpenseCategory.waterTotal, 400000));

      expect((await repo.listByLocationMonth(1, 12, 2026)).length, 2);
      expect((await repo.listByLocationMonth(2, 12, 2026)).length, 1);
      expect((await repo.listByLocationMonth(1, 11, 2026)).length, 1);
      expect((await repo.listByLocationMonth(1, 12, 2025)), isEmpty);
      expect((await repo.listByMonth(12, 2026)).length, 3); // mọi địa điểm

      final got = (await repo.getById(a))!;
      expect(got.amount, 3000000);
      await repo.update(got.copyWith(amount: 3100000, meterUsed: 900));
      final upd = (await repo.getById(a))!;
      expect(upd.amount, 3100000);
      expect(upd.meterUsed, 900);

      await repo.delete(a);
      expect(await repo.getById(a), isNull);
    });

    test('xóa chi phí xóa luôn file ảnh biên lai', () async {
      final rel = await store.saveImage(Uint8List.fromList([1, 2]), 'receipts',
          fileName: 'e1.jpg');
      final id = await app.expenseRepo
          .insert(e(1, 12, ExpenseCategory.repair, 1000, receipt: rel));
      expect(await store.exists(rel), isTrue);
      await app.expenseRepo.delete(id);
      expect(await store.exists(rel), isFalse);
    });

    test('xóa địa điểm xóa chi phí và file biên lai của nó', () async {
      final rel = await store.saveImage(Uint8List.fromList([1]), 'receipts',
          fileName: 'e2.jpg');
      await app.expenseRepo
          .insert(e(2, 12, ExpenseCategory.repair, 1000, receipt: rel));
      await app.locationRepo.delete(2);
      expect(await app.expenseRepo.listByLocationMonth(2, 12, 2026), isEmpty);
      expect(await store.exists(rel), isFalse);
    });
  });

  group('RoomMember', () {
    late int roomId;
    late int tenantId;

    setUp(() async {
      roomId = await app.roomRepo
          .insert(Room(locationId: 1, roomNumber: '101', baseRent: 1000000));
      tenantId = await app.checkInTenant(
          Tenant(roomId: roomId, fullName: 'Chủ HĐ'));
    });

    test('CRUD theo khách', () async {
      final repo = app.memberRepo;
      final id = await repo.insert(RoomMember(
          tenantId: tenantId,
          fullName: 'Vợ',
          phone: '0900000000',
          idCard: '012345678901'));
      await repo.insert(RoomMember(tenantId: tenantId, fullName: 'Con'));
      expect((await repo.listByTenant(tenantId)).length, 2);
      expect(await repo.listByTenant(9999), isEmpty);

      final m = (await repo.getById(id))!;
      expect(m.phone, '0900000000');
      await repo.update(m.copyWith(fullName: 'Vợ A', notes: 'ghi chú'));
      final u = (await repo.getById(id))!;
      expect(u.fullName, 'Vợ A');
      expect(u.notes, 'ghi chú');
      expect(u.idCard, '012345678901');

      await repo.delete(id);
      expect((await repo.listByTenant(tenantId)).length, 1);
    });

    test('xóa người ở cùng xóa file ảnh CCCD', () async {
      final front = await store.saveImage(Uint8List.fromList([1]), 'docs',
          fileName: 'm1_front_1.jpg');
      final id = await app.memberRepo.insert(RoomMember(
          tenantId: tenantId, fullName: 'Con', idFrontPath: front));
      await app.memberRepo.delete(id);
      expect(await store.exists(front), isFalse);
    });

    test('xóa khách: xóa người ở cùng + mọi file ảnh giấy tờ', () async {
      final svc = DocPhotoService(store: store);
      final bytes = Uint8List.fromList([9, 9]);
      final f = await svc.saveTenantDoc(tenantId, TenantDoc.idFront, bytes);
      final c = await svc.saveTenantDoc(tenantId, TenantDoc.contract, bytes);
      await app.tenantRepo.setDocPath(tenantId, TenantDoc.idFront, f);
      await app.tenantRepo.setDocPath(tenantId, TenantDoc.contract, c);
      final mid = await app.memberRepo.insert(RoomMember(
          tenantId: tenantId, fullName: 'Con', idBackPath: await svc.saveMemberDoc(1, false, bytes)));
      final mBack = (await app.memberRepo.getById(mid))!.idBackPath!;

      await app.tenantRepo.delete(tenantId);
      expect(await app.memberRepo.listByTenant(tenantId), isEmpty);
      for (final p in [f, c, mBack]) {
        expect(await store.exists(p), isFalse, reason: p);
      }
    });

    test('xóa phòng: xóa file ảnh giấy tờ của khách và người ở cùng', () async {
      final svc = DocPhotoService(store: store);
      final bytes = Uint8List.fromList([7]);
      final back = await svc.saveTenantDoc(tenantId, TenantDoc.idBack, bytes);
      await app.tenantRepo.setDocPath(tenantId, TenantDoc.idBack, back);
      final mFront = await svc.saveMemberDoc(5, true, bytes);
      await app.memberRepo.insert(RoomMember(
          tenantId: tenantId, fullName: 'Con', idFrontPath: mFront));

      await app.roomRepo.delete(roomId);
      expect(await store.exists(back), isFalse);
      expect(await store.exists(mFront), isFalse);
      expect(await app.tenantRepo.getById(tenantId), isNull);
    });
  });

  group('Ảnh giấy tờ của khách', () {
    test('tên file duy nhất mỗi lần chụp, lưu dưới media/docs', () async {
      final roomId = await app.roomRepo
          .insert(Room(locationId: 1, roomNumber: '201', baseRent: 1));
      final tid =
          await app.checkInTenant(Tenant(roomId: roomId, fullName: 'A'));
      final svc = DocPhotoService(store: store);
      final bytes = Uint8List.fromList([1, 2, 3]);
      final a = await svc.saveTenantDoc(tid, TenantDoc.idFront, bytes);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      final b = await svc.saveTenantDoc(tid, TenantDoc.idFront, bytes);
      expect(a, isNot(b));
      expect(a, startsWith('media/docs/t${tid}_idfront_'));
      expect(a, endsWith('.jpg'));
      expect(MediaStore.isSafeRelativePath(a), isTrue);
    });

    test('setDocPath ghi/xóa đúng cột, không đụng cột khác', () async {
      final roomId = await app.roomRepo
          .insert(Room(locationId: 1, roomNumber: '202', baseRent: 1));
      final tid = await app.checkInTenant(
          Tenant(roomId: roomId, fullName: 'B', phone: '0911'));
      final repo = app.tenantRepo;
      await repo.setDocPath(tid, TenantDoc.idFront, 'media/docs/x.jpg');
      await repo.setDocPath(tid, TenantDoc.contract, 'media/docs/c.jpg');
      var t = (await repo.getById(tid))!;
      expect(t.idFrontPath, 'media/docs/x.jpg');
      expect(t.contractImagePath, 'media/docs/c.jpg');
      expect(t.idBackPath, isNull);
      expect(t.phone, '0911');

      await repo.setDocPath(tid, TenantDoc.idFront, null);
      t = (await repo.getById(tid))!;
      expect(t.idFrontPath, isNull);
      expect(t.contractImagePath, 'media/docs/c.jpg');
    });
  });
}
