import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/tenant.dart';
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

  /// DB v5 có khách mẫu, đóng lại.
  Future<String> buildV5File() async {
    final path = dbPathIn(dir, 'v5.db');
    await buildV1File(path);
    final db =
        await DatabaseHelper.openWithFactory(databaseFactory, path, version: 5);
    await db.insert('tenants', {
      'room_id': 1,
      'full_name': 'Trần Văn B',
      'phone': '0900000000',
      'id_card': '012345678901',
      'deposit': 3000000,
      'notes': 'ghi chú cũ',
      'id_front_path': 'media/x.jpg',
    });
    await db.close();
    return path;
  }

  test('migration v5 -> v6: thêm birth_date, permanent_address; dữ liệu cũ nguyên vẹn',
      () async {
    final path = await buildV5File();
    final before =
        await DatabaseHelper.openWithFactory(databaseFactory, path, version: 5);
    final schemaBefore = await readSchema(before);
    expect(schemaBefore['tenants']!.containsKey('birth_date'), isFalse);
    await before.close();

    final db = await DatabaseHelper.openWithFactory(databaseFactory, path);
    expect((await db.rawQuery('PRAGMA user_version')).first.values.first, 7);
    final schema = await readSchema(db);
    expect(schema['tenants']!['birth_date'], 'TEXT|0|null|0');
    expect(schema['tenants']!['permanent_address'], 'TEXT|0|null|0');

    final rows = await db.query('tenants', orderBy: 'id');
    expect(rows.length, 2); // 1 từ seedV1 + 1 vừa thêm
    final t = Tenant.fromMap(rows.last);
    expect(t.fullName, 'Trần Văn B');
    expect(t.idCard, '012345678901');
    expect(t.deposit, 3000000);
    expect(t.notes, 'ghi chú cũ');
    expect(t.idFrontPath, 'media/x.jpg');
    expect(t.birthDate, isNull);
    expect(t.permanentAddress, isNull);
    await db.close();
  });

  test('schema cài mới v6 == schema sau migration v5 -> v6', () async {
    final freshPath = dbPathIn(dir, 'fresh.db');
    final fresh =
        await DatabaseHelper.openWithFactory(databaseFactory, freshPath);
    final mig = await DatabaseHelper.openWithFactory(
        databaseFactory, await buildV5File());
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

  test('Tenant: birthDate/permanentAddress đi hết toMap/fromMap/copyWith', () {
    final t = Tenant(
      roomId: 1,
      fullName: 'A',
      birthDate: DateTime(1990, 12, 25),
      permanentAddress: 'Hà Nội',
    );
    final back = Tenant.fromMap(t.toMap());
    expect(back.birthDate, DateTime(1990, 12, 25));
    expect(back.permanentAddress, 'Hà Nội');
    final c = back.copyWith(fullName: 'B');
    expect(c.birthDate, DateTime(1990, 12, 25));
    expect(c.permanentAddress, 'Hà Nội');
  });

  test('Tenant không có birth_date/address (như cũ) vẫn lưu & đọc được', () async {
    final db = await DatabaseHelper.openWithFactory(
        databaseFactory, dbPathIn(dir, 'new.db'));
    await db.insert('locations', {'name': 'L'});
    await db.insert('rooms',
        {'location_id': 1, 'room_number': '101', 'base_rent': 1000000});
    final t = Tenant(roomId: 1, fullName: 'Không CCCD', deposit: 1);
    final id = await db.insert('tenants', t.toMap()..remove('id'));
    final back = Tenant.fromMap(
        (await db.query('tenants', where: 'id = ?', whereArgs: [id])).single);
    expect(back.fullName, 'Không CCCD');
    expect(back.birthDate, isNull);
    expect(back.permanentAddress, isNull);
    await db.close();
  });
}
