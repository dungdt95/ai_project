import 'dart:io';

import 'package:appraisal_app/data/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'backup_env.dart';

/// Trạng thái dữ liệu có thể so sánh: tiêu đề hồ sơ, ảnh mà DB tham chiếu và ảnh thật trên đĩa.
Future<Map<String, Object?>> dump(String dbPath, Directory support) async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    dbPath,
    options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
  );
  try {
    final titles = [
      for (final r in await db.query('items', orderBy: 'title')) r['title'],
    ];
    final refs = [
      for (final r in await db.rawQuery(
        'SELECT c.item_id AS i, p.file_name AS f FROM check_photos p '
        'JOIN checks c ON c.id = p.check_id',
      ))
        '${r['i']}/${r['f']}',
    ]..sort();
    final disk = <String>[];
    final items = Directory(p.join(support.path, 'items'));
    if (items.existsSync()) {
      for (final e in items.listSync(recursive: true)) {
        if (e is File) {
          disk.add(p.relative(e.path, from: items.path).replaceAll('\\', '/'));
        }
      }
    }
    disk.sort();
    return {'titles': titles, 'refs': refs, 'disk': disk};
  } finally {
    await db.close();
  }
}

void copyTree(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final e in from.listSync(followLinks: false)) {
    final target = p.join(to.path, p.basename(e.path));
    if (e is Directory) {
      copyTree(e, Directory(target));
    } else if (e is File) {
      e.copySync(target);
    }
  }
}

void main() {
  late BackupEnv env;
  late Directory snaps;
  late Map<String, Object?> oldState;
  late Map<String, Object?> newState;

  setUp(() async {
    env = await BackupEnv.create();
    snaps = await Directory.systemTemp.createTemp('backup_snaps_');
  });
  tearDown(() async {
    await env.dispose();
    if (snaps.existsSync()) await snaps.delete(recursive: true);
  });

  String snapDb(String step) =>
      p.join(snaps.path, step, 'databases', 'appraisal.db');
  Directory snapSupport(String step) =>
      Directory(p.join(snaps.path, step, 'files'));

  /// Chạy một lần khôi phục thật, chụp toàn bộ cây thư mục sau mỗi bước thay thế
  /// (giống thời điểm tiến trình bị giết ngay tại đó).
  Future<void> runAndSnapshot() async {
    await env.addItem('Bản trong sao lưu', photos: 3, seed: 2);
    final backup = await env.service.createBackup();
    newState = await dump(env.dbPath, env.support);
    await env.repo.deleteItem(
      (await env.db.query('items')).first['id']! as String,
    );
    await env.addItem('Bản cũ', photos: 1, seed: 20);
    oldState = await dump(env.dbPath, env.support);
    expect(oldState, isNot(newState));

    env.hook = (step) async =>
        copyTree(env.root, Directory(p.join(snaps.path, step)));
    final outcome = await env.service.restore(backup.file.path);
    env.hook = null;
    env.db = outcome.database;
    expect(outcome.restored, isTrue);
    expect(await dump(env.dbPath, env.support), newState);
  }

  group(
    'recoverInterrupted: bị giết ở MỌI bước → luôn về một trạng thái trọn vẹn',
    () {
      for (final step in ['dbMoved', 'itemsMoved', 'installed', 'opened']) {
        test(
          'bị giết ngay sau "$step" → bản cũ nguyên vẹn, sạch dự phòng',
          () async {
            await runAndSnapshot();
            expect(
              File(p.join(snaps.path, step, 'files', 'restore.marker'))
                  .existsSync(),
              isTrue,
              reason: 'marker phải tồn tại ở bước này',
            );
            await BackupService.recoverInterrupted(
              dbPath: snapDb(step),
              support: snapSupport(step),
            );
            expect(await dump(snapDb(step), snapSupport(step)), oldState);
            final left = [
              for (final e in Directory(
                p.join(snaps.path, step),
              ).listSync(recursive: true))
                if (e.path.endsWith('.bak') ||
                    p.basename(e.path) == 'restore_tmp' ||
                    p.basename(e.path) == 'restore.marker')
                  e.path,
            ];
            expect(left, isEmpty);

            // Chạy lại lần nữa (khởi động tiếp theo): không đổi gì.
            await BackupService.recoverInterrupted(
              dbPath: snapDb(step),
              support: snapSupport(step),
            );
            expect(await dump(snapDb(step), snapSupport(step)), oldState);
          },
        );
      }

      test('marker hỏng / rỗng / nhị phân vẫn kích hoạt phục hồi', () async {
        await runAndSnapshot();
        final marker = File(
          p.join(snaps.path, 'itemsMoved', 'files', 'restore.marker'),
        );
        marker.writeAsBytesSync([0xff, 0xfe, 0x00, 0x01]);
        await BackupService.recoverInterrupted(
          dbPath: snapDb('itemsMoved'),
          support: snapSupport('itemsMoved'),
        );
        expect(
          await dump(snapDb('itemsMoved'), snapSupport('itemsMoved')),
          oldState,
        );

        final marker2 = File(
          p.join(snaps.path, 'installed', 'files', 'restore.marker'),
        )..writeAsBytesSync(const []);
        expect(marker2.lengthSync(), 0);
        await BackupService.recoverInterrupted(
          dbPath: snapDb('installed'),
          support: snapSupport('installed'),
        );
        expect(
          await dump(snapDb('installed'), snapSupport('installed')),
          oldState,
        );
      });

      test(
        'bị giết giữa lúc dọn dự phòng (đã xoá .bak của DB, còn items.bak) → '
        'không được ra DB mới + ảnh cũ',
        () async {
          await runAndSnapshot();
          // _cleanupAfterSuccess xoá file DB .bak trước, rồi mới items.bak, marker cuối cùng.
          for (final s in ['', '-wal', '-shm', '-journal']) {
            final f = File('${snapDb('opened')}$s.bak');
            if (f.existsSync()) f.deleteSync();
          }
          expect(
            Directory(p.join(snaps.path, 'opened', 'files', 'items.bak'))
                .existsSync(),
            isTrue,
          );
          await BackupService.recoverInterrupted(
            dbPath: snapDb('opened'),
            support: snapSupport('opened'),
          );
          final after = await dump(snapDb('opened'), snapSupport('opened'));
          expect(
            equals(oldState).matches(after, {}) ||
                equals(newState).matches(after, {}),
            isTrue,
            reason:
                'phải là cũ hoặc mới trọn vẹn, nhưng được: $after\n'
                'cũ: $oldState\nmới: $newState',
          );
          // Mỗi ảnh DB tham chiếu phải có thật trên đĩa.
          expect(
            (after['disk']! as List).toSet().containsAll(
              (after['refs']! as List).toSet(),
            ),
            isTrue,
            reason: 'DB tham chiếu ảnh không có trên đĩa: $after',
          );
        },
      );

      test(
        'bị giết sau khi xoá cả .bak nhưng chưa xoá marker → giữ bản mới',
        () async {
          await runAndSnapshot();
          for (final s in ['', '-wal', '-shm', '-journal']) {
            final f = File('${snapDb('opened')}$s.bak');
            if (f.existsSync()) f.deleteSync();
          }
          Directory(p.join(snaps.path, 'opened', 'files', 'items.bak'))
              .deleteSync(recursive: true);
          await BackupService.recoverInterrupted(
            dbPath: snapDb('opened'),
            support: snapSupport('opened'),
          );
          expect(await dump(snapDb('opened'), snapSupport('opened')), newState);
        },
      );
    },
  );

  group('recoverInterrupted: trạng thái lạ', () {
    test('marker còn nhưng không có .bak → dữ liệu hiện tại giữ nguyên, marker được dọn', () async {
      await env.addItem('Đang dùng', photos: 2);
      final before = await dump(env.dbPath, env.support);
      File(p.join(env.support.path, 'restore.marker'))
          .writeAsStringSync('swap');
      File(p.join(env.support.path, 'restore_tmp', 'x', 'y.jpg'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);

      await BackupService.recoverInterrupted(
        dbPath: env.dbPath,
        support: env.support,
      );
      expect(await dump(env.dbPath, env.support), before);
      expect(env.leftovers(), isEmpty);
      // DB đang mở vẫn ghi được.
      await env.addItem('Vẫn ghi được', photos: 0);
    });

    test('có .bak nhưng không marker → KHÔNG khôi phục nhầm, dữ liệu sống giữ nguyên', () async {
      await env.addItem('Đang dùng', photos: 2);
      final before = await dump(env.dbPath, env.support);
      File('${env.dbPath}.bak').writeAsBytesSync(List.filled(64, 3));
      File(p.join(env.support.path, 'items.bak', 'z', 'old.jpg'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([9]);

      await BackupService.recoverInterrupted(
        dbPath: env.dbPath,
        support: env.support,
      );
      expect(await dump(env.dbPath, env.support), before);
      expect(File('${env.dbPath}.bak').existsSync(), isTrue);

      // Lần khôi phục kế tiếp dọn sạch phần dư cũ.
      final backup = await env.service.createBackup();
      final outcome = await env.service.restore(backup.file.path);
      env.db = outcome.database;
      expect(outcome.restored, isTrue);
      expect(env.leftovers(), isEmpty);
      expect(await dump(env.dbPath, env.support), before);
    });

    test('thư mục dữ liệu chưa tồn tại (cài mới) → không ném lỗi', () async {
      final root = await Directory.systemTemp.createTemp('fresh_');
      addTearDown(() => root.delete(recursive: true));
      await BackupService.recoverInterrupted(
        dbPath: p.join(root.path, 'databases', 'appraisal.db'),
        support: Directory(p.join(root.path, 'files')),
      );
    });
  });
}
