import 'dart:convert';
import 'dart:io';

import 'package:appraisal_app/core/database/app_database.dart';
import 'package:appraisal_app/data/backup_service.dart';
import 'package:appraisal_app/data/backup_zip.dart';
import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import 'backup_env.dart';

const _fakeKey = 'FAKE-TEST-KEY-not-a-real-secret-123456';

void main() {
  late BackupEnv env;

  setUp(() async => env = await BackupEnv.create());
  tearDown(() => env.dispose());

  Archive readZip(File f) =>
      ZipDecoder().decodeBytes(f.readAsBytesSync(), verify: true);

  group('Tạo bản sao lưu', () {
    test(
      'zip có manifest.json + appraisal.db + items/**, manifest đúng',
      () async {
        await env.addItem('Trầu bà', photos: 2);
        await env.addItem('Kim tiền', photos: 3, seed: 5);
        final progress = <BackupProgress>[];
        final result = await env.service.createBackup(onProgress: progress.add);

        expect(result.file.existsSync(), isTrue);
        expect(
          p.basename(result.file.path),
          'giamdinh-backup-20261205-0930.zip',
        );
        expect(result.sizeBytes, result.file.lengthSync());
        expect(result.file.path, startsWith(env.temp.path));

        final names = readZip(result.file).files
            .where((f) => f.isFile)
            .map((f) => f.name)
            .toList();
        expect(names.first, 'manifest.json');
        expect(names, contains('appraisal.db'));
        final photos = names.where((n) => n.startsWith('items/')).toList();
        expect(photos, hasLength(5));
        expect(names.length, 2 + 5);

        final manifest = jsonDecode(
          utf8.decode(readZip(result.file).findFile('manifest.json')!.content),
        ) as Map<String, Object?>;
        expect(manifest['app'], 'giamdinh');
        expect(manifest['format'], 1);
        expect(manifest['dbVersion'], AppDatabase.version);
        expect(manifest['itemCount'], 2);
        expect(manifest['photoCount'], 5);
        expect(DateTime.parse(manifest['createdAt']! as String).isUtc, isTrue);
        expect(manifest.keys.toSet(), {
          'app',
          'format',
          'createdAt',
          'dbVersion',
          'itemCount',
          'photoCount',
        });

        expect(progress.first.message, contains('chuẩn bị'));
        expect(progress.any((e) => e.fraction == 1.0), isTrue);
        // Thư mục làm việc tạm được dọn.
        expect(
          Directory(p.join(env.temp.path, 'giamdinh_backup_work')).existsSync(),
          isFalse,
        );
      },
    );

    test('không chứa API key: quét byte thô và nội dung từng entry', () async {
      SharedPreferences.setMockInitialValues({
        'ai_settings': '{"model":"m"}',
        'currency': 'USD',
      });
      final keys = MemoryKeyStore(_fakeKey);
      await keys.write(_fakeKey);
      await env.addItem('Hồ sơ', photos: 1);
      final result = await env.service.createBackup();

      final raw = latin1.decode(result.file.readAsBytesSync());
      expect(raw.contains(_fakeKey), isFalse);
      expect(raw.contains('AIza'), isFalse);
      for (final f in readZip(result.file).files.where((f) => f.isFile)) {
        final body = latin1.decode(f.content);
        expect(body.contains(_fakeKey), isFalse, reason: f.name);
        expect(body.contains('gemini_api_key'), isFalse, reason: f.name);
        expect(body.contains('x-goog-api-key'), isFalse, reason: f.name);
      }
      // Cài đặt SharedPreferences cũng không nằm trong bản sao lưu.
      expect(
        readZip(result.file).files.map((f) => f.name),
        isNot(contains('ai_settings')),
      );
      expect(keys.value, _fakeKey);
    });

    test(
      'app trống (không hồ sơ, không thư mục ảnh) vẫn sao lưu được',
      () async {
        final result = await env.service.createBackup();
        expect(result.manifest.itemCount, 0);
        expect(result.manifest.photoCount, 0);
        final names = readZip(result.file).files.map((f) => f.name).toList();
        expect(names, ['manifest.json', 'appraisal.db']);
      },
    );

    test('bản sao lưu cũ trong thư mục tạm bị dọn khi tạo bản mới', () async {
      await env.service.createBackup();
      env.clock.advance(const Duration(minutes: 5));
      final second = await env.service.createBackup();
      final zips = env.temp
          .listSync()
          .where((e) => e.path.endsWith('.zip'))
          .toList();
      expect(zips.map((e) => e.path), [second.file.path]);
    });

    test('DB đang mở vẫn dùng được bình thường sau khi sao lưu', () async {
      final id = await env.addItem('A', photos: 1);
      await env.service.createBackup();
      expect(await env.repo.getItem(id), isNotNull);
      await env.addItem('B', photos: 0);
      expect(await env.db.query('items'), hasLength(2));
    });
  });

  group('Khôi phục round-trip', () {
    test('dữ liệu và ảnh giống hệt sau khôi phục; thay thế toàn bộ dữ liệu hiện tại', () async {
      final a = await env.addItem('Trầu bà', photos: 2);
      await env.addItem('Kim tiền', photos: 3, seed: 7);
      final before = await env.snapshot();
      final backup = await env.service.createBackup();

      // Thay đổi sau khi sao lưu: xoá một hồ sơ, thêm hồ sơ mới.
      await env.repo.deleteItem(a);
      await env.addItem('Hồ sơ mới', photos: 4, seed: 11);
      expect((await env.snapshot())['files'], isNot(before['files']));

      final progress = <BackupProgress>[];
      final outcome = await env.service.restore(
        backup.file.path,
        onProgress: progress.add,
      );
      expect(outcome.restored, isTrue);
      expect(outcome.message, 'Đã khôi phục 2 hồ sơ và 5 ảnh.');
      expect(outcome.manifest?.itemCount, 2);
      env.db = outcome.database;

      final after = await env.snapshot();
      expect(after['tables'], before['tables']);
      expect(after['files'], before['files']);
      expect((after['files']! as Map).length, 5);
      expect(env.leftovers(), isEmpty);
      expect(
        progress.map((e) => e.message),
        containsAll(['Đang kiểm tra bản sao lưu…', 'Đang giải nén…']),
      );
      // DB mới dùng được để ghi tiếp.
      await env.addItem('Sau khôi phục', photos: 1);
      expect(await env.db.query('items'), hasLength(3));
    });

    test('khôi phục sang máy "sạch" (chưa có thư mục ảnh) hoạt động', () async {
      await env.addItem('Trầu bà', photos: 2);
      final before = await env.snapshot();
      final backup = await env.service.createBackup();
      // Giả lập máy mới: xoá toàn bộ ảnh và hồ sơ.
      await env.db.delete('items');
      Directory(p.join(env.support.path, 'items')).deleteSync(recursive: true);

      final outcome = await env.service.restore(backup.file.path);
      env.db = outcome.database;
      expect(outcome.restored, isTrue);
      expect(await env.snapshot(), before);
    });

    test(
      'bản sao lưu không có ảnh → thư mục items rỗng, bản cũ bị thay hoàn toàn',
      () async {
        final backup = await env.service.createBackup();
        await env.addItem('Sẽ biến mất', photos: 2);
        final outcome = await env.service.restore(backup.file.path);
        env.db = outcome.database;
        expect(outcome.restored, isTrue);
        expect(await env.db.query('items'), isEmpty);
        expect(
          Directory(p.join(env.support.path, 'items')).listSync(),
          isEmpty,
        );
      },
    );

    test(
      'inspect trả manifest để hiện hộp thoại xác nhận mà không đụng dữ liệu',
      () async {
        await env.addItem('A', photos: 1);
        final backup = await env.service.createBackup();
        final before = await env.snapshot();
        final m = await env.service.inspect(backup.file.path);
        expect(m.itemCount, 1);
        expect(m.photoCount, 1);
        expect(m.createdAtTime, isNotNull);
        expect(await env.snapshot(), before);
      },
    );
  });

  group('File sao lưu không hợp lệ → lỗi, dữ liệu hiện tại KHÔNG đổi', () {
    late Map<String, Object?> before;
    late String dbPathBefore;

    setUp(() async {
      await env.addItem('Dữ liệu hiện tại', photos: 2);
      before = await env.snapshot();
      dbPathBefore = env.dbPath;
    });

    Future<void> expectRejected(String zipPath, {Matcher? message}) async {
      await expectLater(
        env.service.restore(zipPath),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            message ?? isNotEmpty,
          ),
        ),
      );
      // DB hiện tại vẫn mở và dữ liệu y nguyên (không bị đóng/đổi tên).
      expect(await env.snapshot(), before);
      expect(env.dbPath, dbPathBefore);
      expect(
        env.opens,
        0,
        reason: 'không được mở lại DB khi chưa đụng dữ liệu',
      );
      expect(env.leftovers(), isEmpty);
      // Không có file nào bị ghi ra ngoài thư mục tạm.
      expect(File(p.join(env.root.path, 'evil.txt')).existsSync(), isFalse);
      expect(File(p.join(env.support.path, 'evil.txt')).existsSync(), isFalse);
    }

    final goodDb = <int>[];
    setUp(() async {
      final backup = await env.service.createBackup();
      goodDb
        ..clear()
        ..addAll(
          readZip(backup.file).findFile('appraisal.db')!.content as List<int>,
        );
    });

    test('manifest sai app', () async {
      final z = writeZip(env.temp, 'a.zip', [
        textEntry('manifest.json', manifestText(app: 'khac')),
        bytesEntry('appraisal.db', goodDb),
      ]);
      await expectRejected(
        z,
        message: contains('không phải bản sao lưu của Giám Định AI'),
      );
    });

    test('format lớn hơn hỗ trợ → yêu cầu cập nhật ứng dụng', () async {
      final z = writeZip(env.temp, 'f.zip', [
        textEntry('manifest.json', manifestText(format: 2)),
        bytesEntry('appraisal.db', goodDb),
      ]);
      await expectRejected(z, message: contains('phiên bản mới hơn'));
    });

    test('dbVersion lớn hơn hiện tại → yêu cầu cập nhật ứng dụng', () async {
      final z = writeZip(env.temp, 'v.zip', [
        textEntry(
          'manifest.json',
          manifestText(dbVersion: AppDatabase.version + 1),
        ),
        bytesEntry('appraisal.db', goodDb),
      ]);
      await expectRejected(z, message: contains('phiên bản mới hơn'));
    });

    test('manifest thiếu trường / sai kiểu', () async {
      for (final bad in [
        '{"app":"giamdinh","format":1}',
        manifestText(itemCount: 'nhieu'),
        manifestText(format: '1'),
        manifestText(photoCount: -1),
        '[]',
      ]) {
        final z = writeZip(env.temp, 'm.zip', [
          textEntry('manifest.json', bad),
          bytesEntry('appraisal.db', goodDb),
        ]);
        await expectRejected(z);
      }
    });

    test('manifest không phải JSON', () async {
      final z = writeZip(env.temp, 'j.zip', [
        textEntry('manifest.json', '{không phải json'),
        bytesEntry('appraisal.db', goodDb),
      ]);
      await expectRejected(z, message: contains('JSON hỏng'));
    });

    test('thiếu manifest.json hoặc thiếu appraisal.db', () async {
      await expectRejected(
        writeZip(env.temp, 'n1.zip', [bytesEntry('appraisal.db', goodDb)]),
        message: contains('manifest'),
      );
      await expectRejected(
        writeZip(env.temp, 'n2.zip', [
          textEntry('manifest.json', manifestText()),
        ]),
        message: contains('appraisal.db'),
      );
    });

    test(
      'file không phải zip / zip bị cắt cụt / rỗng / không tồn tại',
      () async {
        final junk = File(p.join(env.temp.path, 'junk.zip'))
          ..writeAsStringSync('đây không phải zip');
        await expectRejected(
          junk.path,
          message: contains('không phải bản sao lưu hợp lệ'),
        );

        final backup = await env.service.createBackup();
        final bytes = backup.file.readAsBytesSync();
        final cut = File(p.join(env.temp.path, 'cut.zip'))
          ..writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
        await expectRejected(
          cut.path,
          message: contains('không phải bản sao lưu hợp lệ'),
        );

        final empty = File(p.join(env.temp.path, 'empty.zip'))
          ..writeAsBytesSync(const []);
        await expectRejected(empty.path);
        await expectRejected(
          p.join(env.temp.path, 'khong-co.zip'),
          message: contains('Không tìm thấy'),
        );
      },
    );

    test('zip slip: ../evil.txt, items/../../evil.txt, đường dẫn tuyệt đối, dấu \\', () async {
      for (final name in [
        '../evil.txt',
        'items/../../evil.txt',
        '/evil.txt',
        'C:/evil.txt',
        'items\\..\\evil.txt',
        'evil.txt',
        'items/./a.jpg',
      ]) {
        final z = writeZip(env.temp, 'slip.zip', [
          textEntry('manifest.json', manifestText()),
          bytesEntry('appraisal.db', goodDb),
          bytesEntry(name, [1, 2, 3]),
        ]);
        await expectRejected(z, message: contains('không an toàn'));
      }
    });

    test(
      'appraisal.db hỏng / không phải SQLite / thiếu bảng / phiên bản lạ',
      () async {
        // 1) rác
        await expectRejected(
          writeZip(env.temp, 'd1.zip', [
            textEntry('manifest.json', manifestText()),
            bytesEntry('appraisal.db', List.filled(4096, 7)),
          ]),
          message: contains('Cơ sở dữ liệu'),
        );
        // 2) SQLite hợp lệ nhưng không phải DB của app
        final other = p.join(env.temp.path, 'other.db');
        final o = await databaseFactoryFfi.openDatabase(other);
        await o.execute('CREATE TABLE x(a INTEGER)');
        await o.execute('PRAGMA user_version = 1');
        await o.close();
        await expectRejected(
          writeZip(env.temp, 'd2.zip', [
            textEntry('manifest.json', manifestText()),
            bytesEntry('appraisal.db', File(other).readAsBytesSync()),
          ]),
          message: contains('Cơ sở dữ liệu'),
        );
        // 3) DB của app nhưng user_version vượt phiên bản hiện tại
        final future = p.join(env.temp.path, 'future.db');
        File(future).writeAsBytesSync(goodDb);
        final f = await databaseFactoryFfi.openDatabase(future);
        await f.execute('PRAGMA user_version = ${AppDatabase.version + 3}');
        await f.close();
        await expectRejected(
          writeZip(env.temp, 'd3.zip', [
            textEntry('manifest.json', manifestText()),
            bytesEntry('appraisal.db', File(future).readAsBytesSync()),
          ]),
          message: contains('phiên bản mới hơn'),
        );
      },
    );

    test('thư mục tạm của lần giải nén lỗi được dọn', () async {
      final z = writeZip(env.temp, 'd4.zip', [
        textEntry('manifest.json', manifestText()),
        bytesEntry('appraisal.db', List.filled(4096, 9)),
        bytesEntry('items/x/a.jpg', [1]),
      ]);
      await expectRejected(z);
      expect(
        Directory(p.join(env.support.path, 'restore_tmp')).existsSync(),
        isFalse,
      );
    });
  });

  group('Lỗi giữa lúc thay thế → phục hồi bản cũ', () {
    for (final step in ['dbMoved', 'itemsMoved', 'installed', 'opened']) {
      test('lỗi sau bước "$step"', () async {
        await env.addItem('Bản trong sao lưu', photos: 2);
        final backup = await env.service.createBackup();
        await env.addItem('Bản hiện tại thêm', photos: 3, seed: 9);
        final before = await env.snapshot();

        env.hook = (s) async {
          if (s == step) throw const FileSystemException('lỗi giả lập');
        };
        final outcome = await env.service.restore(backup.file.path);
        env.hook = null;

        expect(outcome.restored, isFalse);
        expect(outcome.message, contains('Dữ liệu cũ đã được giữ nguyên'));
        env.db = outcome.database;
        expect(await env.snapshot(), before);
        expect(env.leftovers(), isEmpty);
        // DB phục hồi vẫn ghi được.
        await env.addItem('Vẫn dùng được', photos: 0);
      });
    }

    test('DB mới không mở được → phục hồi bản cũ và mở lại', () async {
      await env.addItem('Trong sao lưu', photos: 1);
      final backup = await env.service.createBackup();
      await env.addItem('Hiện tại', photos: 1, seed: 3);
      final before = await env.snapshot();

      env.failNextOpen = true;
      final outcome = await env.service.restore(backup.file.path);
      expect(outcome.restored, isFalse);
      env.db = outcome.database;
      expect(await env.snapshot(), before);
      expect(env.leftovers(), isEmpty);
    });

    test('không phục hồi được cả bản cũ → báo lỗi rõ ràng', () async {
      await env.addItem('A', photos: 0);
      final backup = await env.service.createBackup();
      var calls = 0;
      final service = BackupService(
        database: () => env.db,
        supportDir: () async => env.support,
        tempDir: () async => env.temp,
        openDatabase: () async {
          calls++;
          throw StateError('hỏng hoàn toàn');
        },
        clock: env.clock,
        factory: databaseFactoryFfi,
      );
      await expectLater(
        service.restore(backup.file.path),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            contains('đóng và mở lại ứng dụng'),
          ),
        ),
      );
      expect(calls, 2);
    });
  });

  group('Khôi phục sau khi bị ngắt giữa chừng', () {
    test('còn file đánh dấu → trả về bản cũ khi khởi động', () async {
      await env.addItem('Bản cũ', photos: 2);
      final before = await env.snapshot();
      await env.db.close();

      // Mô phỏng ngắt điện sau khi đã đặt bản mới nhưng chưa dọn bản dự phòng.
      File(env.dbPath).renameSync('${env.dbPath}.bak');
      Directory(p.join(env.support.path, 'items'))
          .renameSync(p.join(env.support.path, 'items.bak'));
      File(env.dbPath)
          .writeAsBytesSync(List.filled(100, 1)); // "bản mới" dở dang
      File(p.join(env.support.path, 'items', 'moi', 'x.jpg'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
      File(p.join(env.support.path, 'restore.marker'))
          .writeAsStringSync('swap');

      await BackupService.recoverInterrupted(
        dbPath: env.dbPath,
        support: env.support,
      );
      env.db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: env.dbPath,
      );
      expect(await env.snapshot(), before);
      expect(env.leftovers(), isEmpty);
    });

    test('không có file đánh dấu → không làm gì', () async {
      await env.addItem('A', photos: 1);
      final before = await env.snapshot();
      await BackupService.recoverInterrupted(
        dbPath: env.dbPath,
        support: env.support,
      );
      expect(await env.snapshot(), before);
    });
  });

  group('discardIfTemporary', () {
    test('chỉ xoá file nằm trong thư mục tạm', () async {
      final inside = File(p.join(env.temp.path, 'file_picker', 'a.zip'))
        ..createSync(recursive: true);
      final outside = File(p.join(env.root.path, 'giu-lai.zip'))
        ..writeAsBytesSync([1]);
      await env.service.discardIfTemporary(inside.path);
      await env.service.discardIfTemporary(outside.path);
      expect(inside.existsSync(), isFalse);
      expect(outside.existsSync(), isTrue);
    });
  });

  group('BackupManifest.fromJson', () {
    Map<String, Object?> valid() => {
      'app': 'giamdinh',
      'format': 1,
      'createdAt': '2026-12-05T02:30:00.000Z',
      'dbVersion': 1,
      'itemCount': 3,
      'photoCount': 9,
    };

    test('hợp lệ → đọc đủ trường, round-trip toJson', () {
      final m = BackupManifest.fromJson(valid());
      expect(m.itemCount, 3);
      expect(m.photoCount, 9);
      expect(m.toJson(), valid());
    });

    test('từng trường sai → BackupException', () {
      for (final mutate in <void Function(Map<String, Object?>)>[
        (m) => m['app'] = 'x',
        (m) => m['app'] = null,
        (m) => m['format'] = 0,
        (m) => m['format'] = 99,
        (m) => m['format'] = '1',
        (m) => m['dbVersion'] = 0,
        (m) => m['dbVersion'] = AppDatabase.version + 1,
        (m) => m['createdAt'] = 5,
        (m) => m['itemCount'] = 1.5,
        (m) => m.remove('photoCount'),
      ]) {
        final m = valid();
        mutate(m);
        expect(
          () => BackupManifest.fromJson(m),
          throwsA(isA<BackupException>()),
        );
      }
      expect(
        () => BackupManifest.fromJson(null),
        throwsA(isA<BackupException>()),
      );
    });
  });

  group('isSafeBackupEntryName', () {
    test('chấp nhận tên hợp lệ', () {
      for (final n in [
        'manifest.json',
        'appraisal.db',
        'items/a/b.jpg',
        'items/x.jpg',
      ]) {
        expect(isSafeBackupEntryName(n), isTrue, reason: n);
      }
      expect(isSafeBackupEntryName('items/', isDirectory: true), isTrue);
      expect(isSafeBackupEntryName('items/a/', isDirectory: true), isTrue);
    });

    test('từ chối tên nguy hiểm hoặc lạ', () {
      for (final n in [
        '',
        '../a',
        'items/../a',
        'items//a',
        '/items/a',
        'C:/a',
        'c:\\a',
        'items\\a.jpg',
        'items/./a',
        'khac/a.jpg',
        'evil.txt',
        'items',
        'manifest.json/x',
        'items/a\u0000b',
        'items/a\nb',
      ]) {
        expect(isSafeBackupEntryName(n), isFalse, reason: n);
      }
      expect(
        isSafeBackupEntryName('manifest.json', isDirectory: true),
        isFalse,
      );
    });
  });
}
