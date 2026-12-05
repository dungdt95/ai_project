import 'dart:io';

import 'package:appraisal_app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/test_data.dart';

void main() {
  late Database db;

  setUp(() async => db = await openTestDb());
  tearDown(() async => db.close());

  Future<List<String>> tables() async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
    );
    return [for (final r in rows) r['name']! as String];
  }

  Future<Set<String>> columns(String table) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return {for (final r in rows) r['name']! as String};
  }

  test('v1 tạo đủ 4 bảng', () async {
    expect(
      await tables(),
      ['check_photos', 'checks', 'chat_messages', 'items']..sort(),
    );
    expect(await db.getVersion(), AppDatabase.version);
    expect(AppDatabase.version, 1);
  });

  test('cột đúng PLAN §3.2', () async {
    expect(
      await columns('items'),
      containsAll([
        'id',
        'title',
        'category_id',
        'notes',
        'tags',
        'is_favorite',
        'purchase_price',
        'purchase_currency',
        'latest_check_id',
        'status_label',
        'search_text',
        'created_at',
        'updated_at',
      ]),
    );
    expect(
      await columns('checks'),
      containsAll([
        'id',
        'item_id',
        'state',
        'context_json',
        'model',
        'prompt_version',
        'identify_json',
        'result_json',
        'price_json',
        'policy_notes',
        'created_at',
        'updated_at',
      ]),
    );
    expect(
      await columns('check_photos'),
      containsAll([
        'id',
        'check_id',
        'slot_id',
        'file_name',
        'width',
        'height',
        'quality_json',
        'sort_order',
        'created_at',
      ]),
    );
    expect(
      await columns('chat_messages'),
      containsAll(['id', 'item_id', 'role', 'text', 'photo_ids', 'created_at']),
    );
  });

  test('PRAGMA foreign_keys bật; khoá ngoại sai bị từ chối', () async {
    final fk = await db.rawQuery('PRAGMA foreign_keys');
    expect(fk.first.values.first, 1);
    await expectLater(
      db.insert('checks', {
        'id': 'c',
        'item_id': 'khong_co',
        'state': 'draft',
        'created_at': 1,
        'updated_at': 1,
      }),
      throwsA(isA<DatabaseException>()),
    );
  });

  test('xoá item cascade sang checks, ảnh và chat', () async {
    await db.insert('items', {
      'id': 'i',
      'category_id': 'plant',
      'created_at': 1,
      'updated_at': 1,
    });
    await db.insert('checks', {
      'id': 'c',
      'item_id': 'i',
      'state': 'draft',
      'created_at': 1,
      'updated_at': 1,
    });
    await db.insert('check_photos', {
      'id': 'p',
      'check_id': 'c',
      'file_name': 'p.jpg',
      'width': 1,
      'height': 1,
      'created_at': 1,
    });
    await db.insert('chat_messages', {
      'id': 'm',
      'item_id': 'i',
      'role': 'user',
      'text': 'hi',
      'created_at': 1,
    });
    await db.delete('items', where: 'id = ?', whereArgs: ['i']);
    for (final t in ['checks', 'check_photos', 'chat_messages']) {
      expect(await db.query(t), isEmpty, reason: t);
    }
  });

  test('mở lại file DB giữ nguyên dữ liệu (không tạo lại bảng)', () async {
    final dir = await Directory.systemTemp.createTemp('appraisal_db_');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, 'appraisal.db');
    final first = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    await first.insert('items', {
      'id': 'i1',
      'category_id': 'plant',
      'title': 'Còn đó',
      'created_at': 1,
      'updated_at': 1,
    });
    await first.close();
    final second = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    addTearDown(second.close);
    final rows = await second.query('items');
    expect(rows.single['title'], 'Còn đó');
    expect(await second.getVersion(), 1);
  });
}
