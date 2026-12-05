import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/data/backup_service.dart';
import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'backup_env.dart';
import 'backup_interrupt_test.dart' show dump;

Archive _arc(List<ArchiveFile> files) {
  final a = Archive();
  for (final f in files) {
    a.add(f);
  }
  return a;
}

void main() {
  late BackupEnv env;

  setUp(() async => env = await BackupEnv.create());
  tearDown(() => env.dispose());

  Archive readZip(File f) =>
      ZipDecoder().decodeBytes(f.readAsBytesSync(), verify: true);

  /// Giải `appraisal.db` trong zip ra file và mở chỉ đọc.
  Future<Database> openZipDb(File zip) async {
    final out = File(p.join(env.temp.path, 'zip_copy_${zip.hashCode}.db'));
    out.writeAsBytesSync(readZip(zip).findFile('appraisal.db')!.content);
    return databaseFactoryFfi.openDatabase(
      out.path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
  }

  /// Zip hợp lệ của dữ liệu hiện tại, trả về các entry để chỉnh rồi đóng lại.
  Future<List<ArchiveFile>> entriesOfRealBackup() async {
    final backup = await env.service.createBackup();
    return [
      for (final f in readZip(backup.file).files)
        ArchiveFile.bytes(f.name, Uint8List.fromList(f.content)),
    ];
  }

  Future<void> expectRejectedUnchanged(String zip) async {
    final before = await env.snapshot();
    await expectLater(
      env.service.restore(zip),
      throwsA(isA<BackupException>()),
    );
    expect(await env.snapshot(), before);
    expect(env.leftovers(), isEmpty);
  }

  Future<void> restoreOk(String zip) async {
    final outcome = await env.service.restore(zip);
    env.db = outcome.database;
    expect(outcome.restored, isTrue);
  }

  group('Sao lưu khi đang ghi song song', () {
    test('ghi liên tục trong lúc sao lưu: không mất ghi, không deadlock, zip nhất quán', () async {
      await env.addItem('Có sẵn', photos: 1);
      // Luồng ghi chạy liên tục suốt thời gian sao lưu (hàng đợi ghi của DB luôn có việc).
      var stop = false;
      var written = 0;
      Future<void> addLoop() async {
        while (!stop) {
          await env.addItem('Song song ${written++}', photos: 1, seed: written);
        }
      }

      // Thêm luồng ghi dồn dập để hàng đợi của DB luôn còn việc chờ.
      Future<void> hammer() async {
        while (!stop) {
          await Future.wait([
            for (var i = 0; i < 20; i++)
              env.db.rawUpdate("UPDATE items SET notes = notes || ''"),
          ]);
        }
      }

      final writer = Future.wait([
        addLoop(),
        addLoop(),
        addLoop(),
        hammer(),
        hammer(),
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final BackupResult result;
      try {
        result = await env.service
            .createBackup(onProgress: (_) {})
            .timeout(const Duration(seconds: 90));
      } finally {
        stop = true;
        await writer;
      }
      // Không mất ghi nào trên DB sống.
      final total = 1 + written;
      expect(await env.db.query('items'), hasLength(total));
      expect(await env.db.query('check_photos'), hasLength(total));

      // DB trong zip: toàn vẹn, là một tập con nhất quán, mọi ảnh nó tham chiếu đều có trong zip.
      final zdb = await openZipDb(result.file);
      try {
        expect(await zdb.rawQuery('PRAGMA quick_check'), [
          {'quick_check': 'ok'},
        ]);
        final n = (await zdb.query('items')).length;
        expect(n, inInclusiveRange(1, total));
        final names = readZip(result.file).files.map((f) => f.name).toSet();
        for (final r in await zdb.rawQuery(
          'SELECT c.item_id AS i, p.file_name AS f FROM check_photos p '
          'JOIN checks c ON c.id = p.check_id',
        )) {
          expect(names, contains('items/${r['i']}/${r['f']}'));
        }
        for (final r in await zdb.query('items')) {
          expect(
            await zdb.query(
              'checks',
              where: 'item_id = ?',
              whereArgs: [r['id']],
            ),
            isNotEmpty,
            reason: 'hồ sơ ${r['title']} không có lượt kiểm tra',
          );
        }
      } finally {
        await zdb.close();
      }

      // Bản sao lưu đó khôi phục được và dữ liệu khớp.
      await restoreOk(result.file.path);
      final restored = await dump(env.dbPath, env.support);
      final refs = (restored['refs']! as List).toSet();
      expect((restored['disk']! as List).toSet().containsAll(refs), isTrue);
    });

    test(
      'lưu kết quả phân tích song song với sao lưu: không deadlock',
      () async {
        final ids = [
          for (var i = 0; i < 3; i++) await env.addItem('Hồ sơ $i', photos: 0),
        ];
        final backupF = env.service.createBackup();
        final updates = [
          for (final id in ids)
            env.repo.updateInfo(
              id,
              title: 'Đổi $id',
              notes: 'n',
              tags: const [],
            ),
        ];
        await Future.wait([backupF, ...updates])
            .timeout(const Duration(seconds: 90));
        expect(
          await env.db.query('items', where: "title LIKE 'Đổi %'"),
          hasLength(3),
        );
      },
    );

    test(
      'DB bật WAL có dữ liệu chưa checkpoint vẫn nằm trong bản sao lưu',
      () async {
        await env.db.rawQuery('PRAGMA journal_mode=WAL');
        await env.db.rawQuery('PRAGMA wal_autocheckpoint=0');
        await env.addItem('Trong WAL 1', photos: 1);
        await env.addItem('Trong WAL 2', photos: 1, seed: 4);
        final wal = File('${env.dbPath}-wal');
        expect(
          wal.existsSync() && wal.lengthSync() > 0,
          isTrue,
          reason: 'điều kiện đầu: dữ liệu phải đang nằm trong -wal',
        );

        final result = await env.service.createBackup();
        final names = readZip(result.file).files.map((f) => f.name).toList();
        expect(
          names.where((n) => n.contains('-wal') || n.contains('-shm')),
          isEmpty,
        );
        expect(result.manifest.itemCount, 2);

        final zdb = await openZipDb(result.file);
        try {
          final titles = [
            for (final r in await zdb.query('items', orderBy: 'title'))
              r['title'],
          ];
          expect(titles, ['Trong WAL 1', 'Trong WAL 2']);
          expect(await zdb.rawQuery('PRAGMA quick_check'), [
            {'quick_check': 'ok'},
          ]);
        } finally {
          await zdb.close();
        }
        await env.addItem('Sau sao lưu', photos: 0);
        expect(await env.db.query('items'), hasLength(3));
      },
    );
  });

  group('Round-trip và dữ liệu lệch', () {
    test(
      'khôi phục bản cũ hơn (ít hồ sơ) rồi sao lưu lại → round-trip nhất quán',
      () async {
        File keepCopy(BackupResult r, String name) =>
            File(p.join(env.root.path, name))
              ..writeAsBytesSync(r.file.readAsBytesSync());

        await env.addItem('Một', photos: 1);
        final b1 = keepCopy(await env.service.createBackup(), 'b1.zip');
        final s1 = await dump(env.dbPath, env.support);
        env.clock.advance(const Duration(minutes: 5));
        await env.addItem('Hai', photos: 2, seed: 3);
        final r2 = await env.service.createBackup();
        expect(r2.manifest.itemCount, 2);
        final b2 = keepCopy(r2, 'b2.zip');
        final s2 = await dump(env.dbPath, env.support);

        await restoreOk(b1.path);
        expect(await dump(env.dbPath, env.support), s1);
        env.clock.advance(const Duration(minutes: 5));
        final r3 = await env.service.createBackup();
        expect(r3.manifest.itemCount, 1);
        expect(r3.manifest.photoCount, 1);
        final b3 = keepCopy(r3, 'b3.zip');

        await restoreOk(b2.path);
        expect(await dump(env.dbPath, env.support), s2);
        await restoreOk(b3.path);
        expect(await dump(env.dbPath, env.support), s1);
        expect(env.leftovers(), isEmpty);
      },
    );

    test(
      'khôi phục khi thư mục items hiện tại rỗng (tồn tại nhưng không có file)',
      () async {
        await env.addItem('Có ảnh', photos: 2);
        final backup = await env.service.createBackup();
        final before = await dump(env.dbPath, env.support);
        Directory(p.join(env.support.path, 'items'))
            .deleteSync(recursive: true);
        Directory(p.join(env.support.path, 'items')).createSync();
        await env.db.delete('items');
        await restoreOk(backup.file.path);
        expect(await dump(env.dbPath, env.support), before);
      },
    );

    test('zip thiếu ảnh mà DB tham chiếu → khôi phục xong, dữ liệu đọc được, ảnh thiếu không làm crash', () async {
      final itemId = await env.addItem('Thiếu ảnh', photos: 3);
      final entries = await entriesOfRealBackup();
      final photos = entries.where((e) => e.name.startsWith('items/')).toList();
      expect(photos, hasLength(3));
      entries.remove(photos.first);
      final zip = writeZip(env.temp, 'missing.zip', entries);

      await restoreOk(zip);
      final shown = await env.repo.photosOfItem(itemId);
      expect(shown, hasLength(3));
      var missing = 0;
      for (final ph in shown) {
        final f = await env.store.fileFor(itemId, ph.fileName);
        if (!f.existsSync()) missing++;
      }
      expect(missing, 1);
      expect(await env.repo.getItem(itemId), isNotNull);
      expect(env.leftovers(), isEmpty);
    });

    test(
      'zip có ảnh thừa không thuộc DB → khôi phục được, DB không đổi',
      () async {
        final itemId = await env.addItem('Thừa ảnh', photos: 1);
        final before = (await dump(env.dbPath, env.support))['refs'];
        final entries = await entriesOfRealBackup();
        entries.add(bytesEntry('items/$itemId/mo-coi.jpg', [1, 2, 3]));
        entries.add(bytesEntry('items/hoso-khong-co/x.jpg', [4]));
        await restoreOk(writeZip(env.temp, 'extra.zip', entries));
        final after = await dump(env.dbPath, env.support);
        expect(after['refs'], before);
        expect(
          after['disk'],
          containsAll(['$itemId/mo-coi.jpg', 'hoso-khong-co/x.jpg']),
        );
        expect(await env.db.query('items'), hasLength(1));
      },
    );

    test('manifest itemCount/photoCount sai thực tế → vẫn dựa dữ liệu thật, không lỗi', () async {
      await env.addItem('Thật', photos: 2);
      final entries = await entriesOfRealBackup();
      entries.removeWhere((e) => e.name == 'manifest.json');
      entries.insert(
        0,
        textEntry('manifest.json', manifestText(itemCount: 99, photoCount: 77)),
      );
      await restoreOk(writeZip(env.temp, 'lie.zip', entries));
      expect(await env.db.query('items'), hasLength(1));
      expect((await dump(env.dbPath, env.support))['disk'], hasLength(2));
    });
  });

  group('Zip: biên và độc hại', () {
    test('entry thư mục hợp lệ (items/, items/sub/) được chấp nhận; thư mục lạ bị từ chối', () async {
      await env.addItem('A', photos: 1);
      final base = await entriesOfRealBackup();
      final ok = [
        ...base,
        ArchiveFile.directory('items/'),
        ArchiveFile.directory('items/sub/'),
        bytesEntry('items/sub/a.jpg', [1]),
      ];
      await restoreOk(writeZip(env.temp, 'dir_ok.zip', ok));
      expect(
        File(p.join(env.support.path, 'items', 'sub', 'a.jpg')).existsSync(),
        isTrue,
      );

      for (final bad in ['evil/', 'appraisal.db/', 'manifest.json/', '../x/']) {
        await expectRejectedUnchanged(
          writeZip(env.temp, 'dir_bad.zip', [
            ...base,
            ArchiveFile.directory(bad),
          ]),
        );
      }
    });

    test('tên Unicode/tiếng Việt có dấu trong items/ được giữ nguyên qua sao lưu và khôi phục', () async {
      await env.addItem('Hồ sơ', photos: 1);
      final dir = Directory(p.join(env.support.path, 'items', 'Hồ sơ cây cảnh'))
        ..createSync(recursive: true);
      File(p.join(dir.path, 'Ảnh đẹp ắằẳ 1.jpg')).writeAsBytesSync([7, 7, 7]);
      final before = await dump(env.dbPath, env.support);
      final backup = await env.service.createBackup();
      Directory(p.join(env.support.path, 'items')).deleteSync(recursive: true);
      await restoreOk(backup.file.path);
      final after = await dump(env.dbPath, env.support);
      expect(after, before);
      expect(after['disk'], contains('Hồ sơ cây cảnh/Ảnh đẹp ắằẳ 1.jpg'));
    });

    test('entry symlink không bao giờ tạo link thật trên đĩa', () async {
      await env.addItem('A', photos: 0);
      final base = await entriesOfRealBackup();
      final zip = writeZip(env.temp, 'link.zip', [
        ...base,
        ArchiveFile.symlink('items/lien-ket', '/etc/passwd'),
        ArchiveFile.symlink('items/lien-ket2', '../../files'),
      ]);
      try {
        await restoreOk(zip);
      } on BackupException {
        // Từ chối cũng là hành vi an toàn.
        return;
      }
      for (final n in ['lien-ket', 'lien-ket2']) {
        final path = p.join(env.support.path, 'items', n);
        final type = FileSystemEntity.typeSync(path, followLinks: false);
        expect(type, isNot(FileSystemEntityType.link), reason: n);
      }
    });

    test('entry trùng tên (manifest / db / ảnh) → từ chối hoặc khôi phục nhất quán', () async {
      await env.addItem('A', photos: 0);
      final base = await entriesOfRealBackup();

      Uint8List dupZip(List<ArchiveFile> files, String from, String to) {
        final bytes = Uint8List.fromList(ZipEncoder().encode(_arc(files)));
        final a = utf8.encode(from);
        final b = utf8.encode(to);
        expect(a.length, b.length);
        for (var i = 0; i + a.length <= bytes.length; i++) {
          var hit = true;
          for (var j = 0; j < a.length; j++) {
            if (bytes[i + j] != a[j]) {
              hit = false;
              break;
            }
          }
          if (hit) bytes.setRange(i, i + a.length, b);
        }
        return bytes;
      }

      Future<String> make(
        String name,
        List<ArchiveFile> files,
        String from,
        String to,
      ) async {
        final path = p.join(env.temp.path, name);
        File(path).writeAsBytesSync(dupZip(files, from, to));
        return path;
      }

      // Thư viện zip gộp entry trùng tên (bản sau thắng) nên không bao giờ thấy 2 manifest/db;
      // yêu cầu: hoặc từ chối nguyên vẹn, hoặc khôi phục ra dữ liệu nhất quán.
      Future<void> expectSafe(String zip) async {
        final before = await env.snapshot();
        try {
          await restoreOk(zip);
          final d = await dump(env.dbPath, env.support);
          expect(
            (d['disk']! as List).toSet().containsAll(
              (d['refs']! as List).toSet(),
            ),
            isTrue,
          );
        } on BackupException {
          expect(await env.snapshot(), before);
        }
        expect(env.leftovers(), isEmpty);
      }

      await expectSafe(
        await make(
          'dup_manifest.zip',
          [...base, textEntry('manifesu.json', manifestText())],
          'manifesu.json',
          'manifest.json',
        ),
      );
      await expectSafe(
        await make(
          'dup_db.zip',
          [
            ...base,
            bytesEntry('appraisal.dc', [1, 2, 3]),
          ],
          'appraisal.dc',
          'appraisal.db',
        ),
      );
      // ảnh trùng: hoặc từ chối, hoặc khôi phục được với đúng một file
      final dupPhoto = await make(
        'dup_photo.zip',
        [
          ...base,
          bytesEntry('items/q/x.jpg', [1]),
          bytesEntry('items/q/y.jpg', [2, 2]),
        ],
        'q/y.jpg',
        'q/x.jpg',
      );
      final before = await env.snapshot();
      try {
        await restoreOk(dupPhoto);
        final f = File(p.join(env.support.path, 'items', 'q', 'x.jpg'));
        expect(f.existsSync(), isTrue);
        expect(await env.db.query('items'), hasLength(1));
      } on BackupException {
        expect(await env.snapshot(), before);
      }
      expect(env.leftovers(), isEmpty);
    });

    test('khai báo kích thước giải nén khổng lồ (zip bomb) → bị chặn, dữ liệu giữ nguyên', () async {
      await env.addItem('A', photos: 1);
      final base = await entriesOfRealBackup();
      final bytes = Uint8List.fromList(
        ZipEncoder().encode(
          _arc([
            ...base,
            bytesEntry('items/bomb1.bin', List.filled(2048, 0)),
            bytesEntry('items/bomb2.bin', List.filled(2048, 0)),
          ]),
        ),
      );
      // Sửa kích thước giải nén khai báo trong central directory thành ~3.75 GB mỗi entry.
      final bd = ByteData.sublistView(bytes);
      var patched = 0;
      for (var i = 0; i + 46 < bytes.length; i++) {
        if (bd.getUint32(i, Endian.little) == 0x02014b50) {
          final nameLen = bd.getUint16(i + 28, Endian.little);
          final name = utf8.decode(bytes.sublist(i + 46, i + 46 + nameLen));
          if (name.startsWith('items/bomb')) {
            bd.setUint32(i + 24, 0xF0000000, Endian.little);
            patched++;
          }
        }
      }
      expect(patched, 2);
      final path = p.join(env.temp.path, 'bomb.zip');
      File(path).writeAsBytesSync(bytes);
      await expectRejectedUnchanged(path);
    });

    test('tên entry có ký tự điều khiển / rất dài bị từ chối', () async {
      await env.addItem('A', photos: 0);
      final base = await entriesOfRealBackup();
      for (final name in [
        'items/a\u0001b.jpg',
        'items/${'x' * 60000}.jpg',
        'items//a.jpg',
      ]) {
        await expectRejectedUnchanged(
          writeZip(env.temp, 'ctl.zip', [
            ...base,
            bytesEntry(name, [1]),
          ]),
        );
      }
    });
  });

  group('Không lộ bí mật', () {
    test('không chứa SharedPreferences, file cache/temp, hay file lạ trong thư mục dữ liệu', () async {
      SharedPreferences.setMockInitialValues({
        'ai_settings': '{"model":"zz-model-secret"}',
        'currency': 'ZZCUR',
        'onboarding_accepted_v1': true,
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('another', 'zz-pref-secret');
      File(p.join(env.temp.path, 'cache_secret.txt'))
          .writeAsStringSync('zz-cache-secret');
      File(p.join(env.support.path, 'shared_prefs.xml'))
          .writeAsStringSync('zz-support-secret');
      File(p.join(env.support.path, 'key.properties'))
          .writeAsStringSync('storePassword=zz-signing-secret');
      await env.addItem('Hồ sơ', photos: 1);

      final result = await env.service.createBackup();
      final zip = readZip(result.file);
      final names = zip.files
          .where((f) => f.isFile)
          .map((f) => f.name)
          .toList();
      for (final n in names) {
        expect(
          n == 'manifest.json' || n == 'appraisal.db' || n.startsWith('items/'),
          isTrue,
          reason: 'entry lạ: $n',
        );
      }
      final raw = latin1.decode(result.file.readAsBytesSync());
      for (final f in zip.files.where((f) => f.isFile)) {
        final body = latin1.decode(f.content);
        for (final secret in [
          'zz-model-secret',
          'ZZCUR',
          'zz-pref-secret',
          'zz-cache-secret',
          'zz-support-secret',
          'zz-signing-secret',
          'onboarding_accepted',
        ]) {
          expect(
            body.contains(secret),
            isFalse,
            reason: '$secret trong ${f.name}',
          );
        }
      }
      expect(raw.contains('zz-cache-secret'), isFalse);

      // DB chỉ có 4 bảng nghiệp vụ, không bảng cài đặt/khoá.
      final zdb = await openZipDb(result.file);
      try {
        final tables = {
          for (final r in await zdb.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table'",
          ))
            r['name'],
        };
        expect(
          tables.difference({
            'items',
            'checks',
            'check_photos',
            'chat_messages',
            'sqlite_sequence',
          }),
          isEmpty,
        );
      } finally {
        await zdb.close();
      }
    });
  });
}
