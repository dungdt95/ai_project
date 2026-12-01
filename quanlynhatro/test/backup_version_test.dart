import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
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

  Future<String> makeDb(int version) async {
    final path = dbPathIn(dir, 'v$version.db');
    final db = await databaseFactory.openDatabase(path,
        options: OpenDatabaseOptions(
            version: version,
            onCreate: (db, v) => db.execute('CREATE TABLE t (id INTEGER)')));
    await db.close();
    return path;
  }

  test('readUserVersion đọc đúng user_version', () async {
    expect(
        await BackupService.readUserVersion(databaseFactory, await makeDb(2)),
        2);
    expect(
        await BackupService.readUserVersion(databaseFactory, await makeDb(7)),
        7);
  });

  test('B7: backup version > dbVersion bị từ chối với thông báo tiếng Việt',
      () async {
    final path = await makeDb(DatabaseHelper.dbVersion + 1);
    expect(
      () => BackupService.assertBackupDbCompatible(databaseFactory, path),
      throwsA(predicate(
          (e) => e.toString().contains('phiên bản app mới hơn'))),
    );
  });

  test('backup version <= dbVersion được chấp nhận', () async {
    await BackupService.assertBackupDbCompatible(
        databaseFactory, await makeDb(DatabaseHelper.dbVersion));
    await BackupService.assertBackupDbCompatible(
        databaseFactory, await makeDb(1));
  });

  test('file không phải SQLite -> lỗi không hợp lệ', () async {
    final f = File(dbPathIn(dir, 'bad.db'))
      ..writeAsStringSync('khong phai sqlite' * 20);
    expect(
      () => BackupService.assertBackupDbCompatible(databaseFactory, f.path),
      throwsA(predicate((e) => e.toString().contains('không hợp lệ'))),
    );
  });
}
