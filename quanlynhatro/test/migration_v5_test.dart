import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/services/backup_service.dart';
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

  /// Dựng file DB v4 (v1 migrate lên v4) kèm vài hóa đơn mẫu rồi đóng lại.
  Future<String> buildV4File() async {
    final path = dbPathIn(dir, 'v4.db');
    await buildV1File(path);
    final db =
        await DatabaseHelper.openWithFactory(databaseFactory, path, version: 4);
    // A: đã thu, có phụ phí dương, điện+nước dùng bình thường
    await db.insert('invoices', {
      'room_id': 1, 'month': 10, 'year': 2026,
      'rent_fee': 2000000, 'internet_fee': 100000, 'elevator_fee': 20000,
      'washing_fee': 30000,
      'elec_old': 10, 'elec_new': 60, 'elec_unit_price': 4000,
      'water_old': 5, 'water_new': 8, 'water_unit_price': 32000,
      'extra_fee': 50000, 'is_paid': 1,
      'paid_date': '2026-10-06T08:00:00.000',
      'created_at': '2026-10-01T00:00:00.000',
    });
    // B: đã thu, số điện mới < số cũ (dùng = 0), giảm trừ âm, paid_date NULL
    await db.insert('invoices', {
      'room_id': 1, 'month': 9, 'year': 2026,
      'rent_fee': 1500000,
      'elec_old': 60, 'elec_new': 10, 'elec_unit_price': 4000,
      'water_old': 3, 'water_new': 4, 'water_unit_price': 30000,
      'extra_fee': -100000, 'is_paid': 1,
      'created_at': '2026-09-01T00:00:00.000',
    });
    // C: chưa thu
    await db.insert('invoices', {
      'room_id': 1, 'month': 8, 'year': 2026,
      'rent_fee': 1000000, 'is_paid': 0,
      'created_at': '2026-08-01T00:00:00.000',
    });
    await db.close();
    return path;
  }

  test('migration v4 -> v5: HĐ đã thu có đúng 1 payment bằng Invoice.total',
      () async {
    final path = await buildV4File();
    final db = await DatabaseHelper.openWithFactory(databaseFactory, path,
        version: 5);
    expect((await db.rawQuery('PRAGMA user_version')).first.values.first, 5);

    final invoices = await db.query('invoices', orderBy: 'id');
    expect(invoices.length, 4); // 1 từ seedV1 + A, B, C
    final payments = await db.query('payments', orderBy: 'invoice_id');
    // seedV1 (đã thu) + A + B = 3; C chưa thu = không có
    expect(payments.length, 3);

    for (final row in invoices) {
      final inv = Invoice.fromMap(row);
      final pays =
          payments.where((p) => p['invoice_id'] == row['id']).toList();
      if (row['is_paid'] == 1) {
        expect(pays.length, 1, reason: 'HĐ ${row['id']} phải có 1 payment');
        expect(pays.single['amount'], inv.total,
            reason: 'HĐ ${row['id']}: payment phải bằng Invoice.total');
        expect(pays.single['method'], 'transfer');
      } else {
        expect(pays, isEmpty);
      }
    }

    int amountOf(int invoiceId) => payments
        .firstWhere((p) => p['invoice_id'] == invoiceId)['amount'] as int;
    // seedV1: 2.000.000 + 50*4000
    expect(amountOf(1), 2200000);
    // A: 2.000.000+100.000+20.000+30.000+50.000 + 50*4000 + 3*32000
    expect(amountOf(2), 2496000);
    // B: 1.500.000 - 100.000 + 0 (điện không âm) + 1*30000
    expect(amountOf(3), 1430000);

    // paid_at: paid_date nếu có, không thì created_at
    String paidAt(int invoiceId) => payments
        .firstWhere((p) => p['invoice_id'] == invoiceId)['paid_at'] as String;
    expect(paidAt(1), '2026-11-05T00:00:00.000');
    expect(paidAt(2), '2026-10-06T08:00:00.000');
    expect(paidAt(3), '2026-09-01T00:00:00.000');

    // Cột/bảng mới đúng mặc định, dữ liệu cũ nguyên vẹn
    for (final row in invoices) {
      expect(row['prev_debt'], 0);
      expect(row['debt_carried_to'], isNull);
    }
    expect(invoices.first['is_paid'], 1);
    expect(invoices.first['paid_date'], '2026-11-05T00:00:00.000');
    final tenant = (await db.query('tenants')).single;
    expect(tenant['full_name'], 'Nguyễn Văn A');
    expect(tenant['id_front_path'], isNull);
    expect(tenant['id_back_path'], isNull);
    expect(tenant['contract_image_path'], isNull);
    expect(tenant['move_out_date'], isNull);
    expect(await db.query('expenses'), isEmpty);
    expect(await db.query('room_members'), isEmpty);
    await db.close();
  });

  test('restore backup v4 lên app v5: được chấp nhận và tự migrate', () async {
    final path = await buildV4File();
    // Bước kiểm tra của BackupService.restore
    await BackupService.assertBackupDbCompatible(databaseFactory, path);
    expect(await BackupService.readUserVersion(databaseFactory, path), 4);
    // Mở bằng onUpgrade của app (v5 -> v6 khi app lên v6)
    final db = await DatabaseHelper.openWithFactory(databaseFactory, path);
    expect((await db.rawQuery('PRAGMA user_version')).first.values.first, 7);
    expect((await db.query('payments')).length, 3);
    await db.close();
  });
}
