import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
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

  test('dbVersion = 7', () {
    expect(DatabaseHelper.dbVersion, 7);
  });

  test('migration v1 -> v2: có bảng locations + cột rooms.location_id',
      () async {
    final path = dbPathIn(dir);
    await buildV1File(path);

    final db =
        await DatabaseHelper.openWithFactory(databaseFactory, path, version: 2);
    final schema = await readSchema(db);
    expect(schema.containsKey('locations'), isTrue);
    expect(schema['rooms']!.containsKey('location_id'), isTrue);

    final locs = await db.query('locations');
    expect(locs.length, 1);
    expect(locs.first['name'], 'Nhà Test');
    expect(locs.first['elec_price'], 4000);

    final rooms = await db.query('rooms');
    expect(rooms.length, 1);
    expect(rooms.first['location_id'], 1);
    expect(rooms.first['room_number'], '101');
    await db.close();
  });

  test('migration v1 -> v4: dữ liệu cũ nguyên vẹn, cột mới đúng mặc định',
      () async {
    final path = dbPathIn(dir);
    await buildV1File(path);

    final db =
        await DatabaseHelper.openWithFactory(databaseFactory, path, version: 4);
    expect((await db.rawQuery('PRAGMA user_version')).first.values.first, 4);

    final inv = (await db.query('invoices')).single;
    expect(inv['rent_fee'], 2000000);
    expect(inv['elec_new'], 60);
    expect(inv['is_paid'], 1);
    expect(inv['paid_date'], '2026-11-05T00:00:00.000');
    expect(inv['extra_fee'], 0);
    expect(inv['extra_fee_note'], isNull);
    expect(inv['notes'], isNull);

    final room = (await db.query('rooms')).single;
    expect(room['meter_label'], 'T1'); // 101 -> T1 (gợi ý)
    expect(inv['elec_image_path'], isNull);
    expect(inv['water_image_path'], isNull);

    expect((await db.query('tenants')).single['full_name'], 'Nguyễn Văn A');
    expect((await db.query('settings')).length, 4);

    final loc = (await db.query('locations')).single;
    expect(loc['bank_name'], 'acb');
    expect(loc['bank_bin'], '970416'); // ACB, không phân biệt hoa thường
    await db.close();
  });

  test('migration v2 -> v3 từ DB v2 thật (đã có locations)', () async {
    final path = dbPathIn(dir);
    // Dựng DB v2 bằng schema viết tay (v1 + locations + rooms.location_id).
    final v2 = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, v) async {
          await createV1Schema(db);
          await seedV1(db, bankName: 'Ngân hàng lạ');
          await db.execute('''
            CREATE TABLE locations (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL, address TEXT, owner_name TEXT,
              owner_phone TEXT, bank_name TEXT, bank_account TEXT,
              bank_holder TEXT, transfer_template TEXT,
              elec_price INTEGER DEFAULT 3500,
              water_price INTEGER DEFAULT 32000,
              invoice_footer TEXT, qr_image_path TEXT,
              sort_order INTEGER DEFAULT 0, created_at TEXT)
          ''');
          await db.execute(
              'ALTER TABLE rooms ADD COLUMN location_id INTEGER NOT NULL DEFAULT 1');
          await db
              .insert('locations', {'name': 'A', 'bank_name': 'Vietcombank'});
          await db.insert('locations', {'name': 'B', 'bank_name': 'vcb'});
          await db.insert('locations', {'name': 'C'});
        },
      ),
    );
    await v2.close();

    final db = await DatabaseHelper.openWithFactory(databaseFactory, path);
    final locs = await db.query('locations', orderBy: 'id');
    expect(locs.length, 3);
    expect(locs[0]['bank_bin'], isNull); // "Vietcombank" không khớp shortName
    expect(locs[1]['bank_bin'], '970436'); // vcb -> VCB
    expect(locs[2]['bank_bin'], isNull);
    expect((await db.query('invoices')).single['extra_fee'], 0);
    expect((await db.query('rooms')).single['location_id'], 1);
    await db.close();
  });

  test('migration v3 -> v4: cột ảnh + meter_label gợi ý, dữ liệu cũ nguyên vẹn',
      () async {
    final path = dbPathIn(dir);
    final v3raw = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, v) async {
          await createV1Schema(db);
          await seedV1(db);
          await db.execute(
              'ALTER TABLE rooms ADD COLUMN location_id INTEGER NOT NULL DEFAULT 1');
          await db.execute('ALTER TABLE invoices ADD COLUMN extra_fee INTEGER DEFAULT 0');
          await db.execute('ALTER TABLE invoices ADD COLUMN extra_fee_note TEXT');
          await db.execute('ALTER TABLE invoices ADD COLUMN notes TEXT');
        },
      ),
    );
    final v3 = v3raw;
    // Dữ liệu mẫu v3 (rooms 101 từ seedV1) + thêm phòng.
    expect((await readSchema(v3))['rooms']!.containsKey('meter_label'), isFalse);
    for (final n in ['201', '202', '601', 'P.A', '1001']) {
      await v3.insert('rooms', {'room_number': n, 'base_rent': 1000000});
    }
    await v3.close();

    final db = await DatabaseHelper.openWithFactory(databaseFactory, path);
    final schema = await readSchema(db);
    expect(schema['rooms']!.containsKey('meter_label'), isTrue);
    expect(schema['invoices']!.containsKey('elec_image_path'), isTrue);
    expect(schema['invoices']!.containsKey('water_image_path'), isTrue);

    final rooms = await db.query('rooms', orderBy: 'id');
    final labels = {for (final r in rooms) r['room_number']: r['meter_label']};
    expect(labels['101'], 'T1');
    expect(labels['201'], 'T2-1');
    expect(labels['202'], 'T2-2');
    expect(labels['601'], 'T6-1'); // chỉ là gợi ý; thực tế T6-2, chủ nhà sửa
    expect(labels['P.A'], isNull);
    expect(labels['1001'], isNull);

    final inv = (await db.query('invoices')).single;
    expect(inv['rent_fee'], 2000000); // dữ liệu cũ nguyên vẹn
    expect(inv['elec_image_path'], isNull);
    expect(inv['water_image_path'], isNull);
    await db.close();
  });

  test('schema cài mới v6 == schema sau migration v1 -> v6', () async {
    final freshPath = dbPathIn(dir, 'fresh.db');
    final migPath = dbPathIn(dir, 'mig.db');
    await buildV1File(migPath);

    final fresh =
        await DatabaseHelper.openWithFactory(databaseFactory, freshPath);
    final mig = await DatabaseHelper.openWithFactory(databaseFactory, migPath);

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
}
