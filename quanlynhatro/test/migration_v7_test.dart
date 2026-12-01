import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/maintenance_log.dart';
import 'package:quanlynhatro/models/room_asset.dart';
import 'package:quanlynhatro/repositories/room_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

void main() {
  late Directory dir;

  setUpAll(initFfi);
  setUp(() => dir = makeTempDir());
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  });

  /// DB v6 có dữ liệu mẫu (1 phòng, 1 khách, 1 hóa đơn), đóng lại.
  Future<String> buildV6File() async {
    final path = dbPathIn(dir, 'v6.db');
    await buildV1File(path);
    final db =
        await DatabaseHelper.openWithFactory(databaseFactory, path, version: 6);
    await db.insert('tenants', {
      'room_id': 1,
      'full_name': 'Trần Văn B',
      'birth_date': '1990-01-02T00:00:00.000',
      'permanent_address': 'Hà Nội',
    });
    await db.close();
    return path;
  }

  test('migration v6 -> v7: thêm room_assets, maintenance_logs; dữ liệu cũ nguyên vẹn',
      () async {
    final path = await buildV6File();
    final before =
        await DatabaseHelper.openWithFactory(databaseFactory, path, version: 6);
    final schemaBefore = await readSchema(before);
    expect(schemaBefore.containsKey('room_assets'), isFalse);
    expect(schemaBefore.containsKey('maintenance_logs'), isFalse);
    await before.close();

    final db = await DatabaseHelper.openWithFactory(databaseFactory, path);
    expect((await db.rawQuery('PRAGMA user_version')).first.values.first, 7);
    final schema = await readSchema(db);
    expect(schema['room_assets']!.keys,
        containsAll(['id', 'room_id', 'name', 'quantity', 'condition', 'notes']));
    expect(schema['room_assets']!['quantity'], 'INTEGER|0|1|0');
    expect(schema['room_assets']!['condition'], "TEXT|0|'good'|0");
    expect(
        schema['maintenance_logs']!.keys,
        containsAll([
          'id',
          'room_id',
          'title',
          'description',
          'status',
          'cost',
          'reported_at',
          'resolved_at',
          'expense_id'
        ]));
    expect(schema['maintenance_logs']!['status'], "TEXT|0|'open'|0");
    expect(schema['maintenance_logs']!['cost'], 'INTEGER|0|0|0');

    // Dữ liệu cũ nguyên vẹn.
    expect((await db.query('rooms')).length, 1);
    expect((await db.query('invoices')).length, 1);
    final tenants = await db.query('tenants', orderBy: 'id');
    expect(tenants.length, 2);
    expect(tenants.last['full_name'], 'Trần Văn B');
    expect(tenants.last['permanent_address'], 'Hà Nội');
    expect((await db.query('room_assets')), isEmpty);
    expect((await db.query('maintenance_logs')), isEmpty);

    // Mặc định khi chèn tối thiểu.
    await db.insert('room_assets', {'room_id': 1, 'name': 'Điều hòa'});
    await db.insert('maintenance_logs', {'room_id': 1, 'title': 'Hỏng vòi'});
    final a = RoomAsset.fromMap((await db.query('room_assets')).single);
    expect(a.quantity, 1);
    expect(a.condition, AssetCondition.good);
    final m = MaintenanceLog.fromMap((await db.query('maintenance_logs')).single);
    expect(m.status, MaintenanceStatus.open);
    expect(m.cost, 0);
    expect(m.expenseId, isNull);
    await db.close();
  });

  test('schema cài mới v7 == schema sau migration v6 -> v7', () async {
    final fresh = await DatabaseHelper.openWithFactory(
        databaseFactory, dbPathIn(dir, 'fresh.db'));
    final mig = await DatabaseHelper.openWithFactory(
        databaseFactory, await buildV6File());
    final a = await readSchema(fresh);
    final b = await readSchema(mig);
    expect(b.keys.toSet(), a.keys.toSet());
    for (final t in a.keys) {
      expect(b[t], a[t], reason: 'Bảng $t khác nhau');
    }
    expect(await readIndexNames(mig), await readIndexNames(fresh));
    await fresh.close();
    await mig.close();
  });

  test('RoomRepository.delete xóa cả room_assets và maintenance_logs của phòng',
      () async {
    final db = await DatabaseHelper.openWithFactory(
        databaseFactory, dbPathIn(dir, 'del.db'));
    DatabaseHelper.instance.setDatabaseForTest(db);
    await db.insert('locations', {'name': 'L'});
    final r1 = await db.insert(
        'rooms', {'location_id': 1, 'room_number': '101', 'base_rent': 1});
    final r2 = await db.insert(
        'rooms', {'location_id': 1, 'room_number': '102', 'base_rent': 1});
    for (final r in [r1, r2]) {
      await db.insert('room_assets', {'room_id': r, 'name': 'Giường'});
      await db.insert('maintenance_logs', {'room_id': r, 'title': 'Sự cố'});
    }
    await RoomRepository().delete(r1);
    final assets = await db.query('room_assets');
    final logs = await db.query('maintenance_logs');
    expect(assets.length, 1);
    expect(assets.single['room_id'], r2);
    expect(logs.length, 1);
    expect(logs.single['room_id'], r2);
    DatabaseHelper.instance.setDatabaseForTest(null);
    await db.close();
  });

  test('RoomAsset / MaintenanceLog đi hết toMap/fromMap/copyWith', () {
    const a = RoomAsset(
        roomId: 1,
        name: 'Điều hòa',
        quantity: 2,
        condition: AssetCondition.worn,
        notes: 'Daikin');
    final ab = RoomAsset.fromMap(a.toMap());
    expect(ab.quantity, 2);
    expect(ab.conditionLabel, 'Cũ');
    expect(ab.notes, 'Daikin');
    expect(ab.copyWith(name: 'X').notes, 'Daikin');
    expect(ab.copyWith(clearNotes: true).notes, isNull);

    final l = MaintenanceLog(
      roomId: 1,
      title: 'Hỏng vòi',
      description: 'Rò nước',
      status: MaintenanceStatus.done,
      cost: 150000,
      reportedAt: DateTime(2026, 11, 1),
      resolvedAt: DateTime(2026, 11, 5),
      expenseId: 9,
    );
    final lb = MaintenanceLog.fromMap(l.toMap());
    expect(lb.statusLabel, 'Xong');
    expect(lb.cost, 150000);
    expect(lb.resolvedAt, DateTime(2026, 11, 5));
    expect(lb.expenseId, 9);
    expect(lb.copyWith(title: 'Y').expenseId, 9);
    expect(lb.copyWith(clearExpenseId: true).expenseId, isNull);
  });
}
