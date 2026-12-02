import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show TableInfo, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/core/app_version.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/backup/backup_meta.dart';
import 'package:jpstudy/data/backup/backup_service.dart';
import 'package:jpstudy/data/backup/progress_db_host.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:path/path.dart' as p;

import '../support/pack_fixtures.dart';

/// Host thử nghiệm: progress.db thật trên đĩa; [failNextOpen] làm lần mở lại kế tiếp thất bại (giả lập lỗi giữa chừng).
class FileHost implements ProgressDbHost {
  FileHost(this.progressFile) : progress = ProgressDatabase(NativeDatabase(progressFile));

  @override
  final File progressFile;
  @override
  ProgressDatabase progress;
  int opens = 0;
  bool failNextOpen = false;

  @override
  Future<void> reopenProgress() async {
    opens++;
    if (failNextOpen) {
      failNextOpen = false;
      throw StateError('mở DB thất bại (giả lập)');
    }
    progress = ProgressDatabase(NativeDatabase(progressFile));
  }
}

Future<void> seed(ProgressDatabase db) async {
  await db
      .into(db.srsCards)
      .insert(SrsCardsCompanion.insert(itemUid: 'n5s_v_0001', itemType: 'vocab', dueAt: 1000, createdAt: 900));
  await db
      .into(db.srsCards)
      .insert(SrsCardsCompanion.insert(itemUid: 'note_1', itemType: 'note', dueAt: 2000, createdAt: 900));
  await db.into(db.reviewLogs).insert(ReviewLogsCompanion.insert(itemUid: 'n5s_v_0001', rating: 3, reviewedAt: 1500));
  await db
      .into(db.examAttempts)
      .insert(
        ExamAttemptsCompanion.insert(
          examUid: 'n5s_exam_1',
          mode: 'real',
          answersJson: '{}',
          groupScoresJson: '{"vocab":50}',
          totalScore: 120,
          isPassed: true,
          durationSec: 1800,
          takenAt: 3000,
        ),
      );
  await db
      .into(db.personalNotes)
      .insert(
        PersonalNotesCompanion.insert(
          uid: 'note_1',
          title: '会社',
          meaningVi: const Value('công ty'),
          createdAt: 1,
          updatedAt: 1,
        ),
      );
  await db.setSetting('drive_folder_id', 'folder_abc_123456');
}

Future<Map<String, Object?>> snapshotOf(ProgressDatabase db) async => {
  'cards': [for (final c in await db.select(db.srsCards).get()) c.toJson()],
  'logs': [for (final c in await db.select(db.reviewLogs).get()) c.toJson()],
  'attempts': [for (final c in await db.select(db.examAttempts).get()) c.toJson()],
  'notes': [for (final c in await db.select(db.personalNotes).get()) c.toJson()],
  'settings': await db.allSettings(),
};

void main() {
  late TestEnv env;
  late FileHost host;
  late BackupService service;
  late Directory work;

  setUp(() async {
    env = TestEnv.create();
    host = FileHost(File(p.join(env.tmp.path, 'databases', 'progress.db'))..createSync(recursive: true));
    work = Directory(p.join(env.tmp.path, 'backup_work'));
    service = BackupService(host: host, workDir: work, clock: env.clock, appVersion: appVersion);
    await seed(host.progress);
  });

  tearDown(() async {
    await host.progress.close();
    await env.dispose();
  });

  Future<File> backupFile() async => service.createBackup();

  test('tên file và meta.json của bản sao lưu', () async {
    final f = await backupFile();
    expect(p.basename(f.path), matches(RegExp(r'^jpstudy_backup_\d{4}-\d{2}-\d{2}_\d{4}\.jpbackup$')));
    final entries = readZip(f);
    expect(entries.keys.toSet(), {'progress.db', 'meta.json'});
    final meta = BackupMeta.parse(utf8.decode(entries['meta.json']!));
    expect(meta.backupVersion, 1);
    expect(meta.progressSchemaVersion, host.progress.schemaVersion);
    expect(meta.appVersion, appVersion);
    expect((meta.cardCount, meta.attemptCount, meta.noteCount), (2, 1, 1));
    expect(meta.createdAt, env.clock.now());
  });

  test('round-trip: backup → xoá dữ liệu → restore → dữ liệu khớp, giữ progress.db.bak', () async {
    final before = await snapshotOf(host.progress);
    final f = await backupFile();

    final db = host.progress;
    for (final t in <TableInfo>[db.srsCards, db.reviewLogs, db.examAttempts, db.personalNotes, db.appSettings]) {
      await db.delete(t).go();
    }
    expect(await db.countSrsCards(), 0);

    final preview = await service.inspect(f);
    expect((preview.meta.cardCount, preview.meta.attemptCount, preview.meta.noteCount), (2, 1, 1));
    await service.restore(preview);

    expect(await snapshotOf(host.progress), before);
    expect(File('${host.progressFile.path}.bak').existsSync(), isTrue);
    expect(preview.dir.existsSync(), isFalse, reason: 'thư mục tạm phải được dọn');
  });

  test('round-trip khi progress.db hiện tại bị làm hỏng', () async {
    final before = await snapshotOf(host.progress);
    final f = await backupFile();
    await host.progress.close();
    host.progressFile.writeAsBytesSync(List.filled(4096, 0x41)); // rác

    await service.restore(await service.inspect(f));
    expect(await snapshotOf(host.progress), before);
  });

  test('restore không đụng các file khác (content.db, gói)', () async {
    final content = File(p.join(host.progressFile.parent.path, 'content.db'))..writeAsBytesSync([1, 2, 3, 4]);
    final f = await backupFile();
    await service.restore(await service.inspect(f));
    expect(content.readAsBytesSync(), [1, 2, 3, 4]);
  });

  test('lỗi khi mở lại DB sau khi thay file → trả lại bản cũ nguyên vẹn', () async {
    final f = await backupFile();
    await host.progress
        .into(host.progress.personalNotes)
        .insert(PersonalNotesCompanion.insert(uid: 'note_2', title: '学校', createdAt: 5, updatedAt: 5));
    final before = await snapshotOf(host.progress);

    final preview = await service.inspect(f);
    host.failNextOpen = true;
    await expectLater(service.restore(preview), throwsA(isA<BackupException>()));

    expect(await snapshotOf(host.progress), before, reason: 'dữ liệu cũ (kèm note_2) phải còn nguyên');
    expect(File('${host.progressFile.path}.bak').existsSync(), isFalse);
    expect(host.opens, 2); // lần lỗi + lần mở lại bản cũ
  });

  test('đổi tên progress.db → .bak thất bại → KHÔNG xoá DB hiện tại (hồi quy mất dữ liệu)', () async {
    final f = await backupFile();
    await host.progress
        .into(host.progress.personalNotes)
        .insert(PersonalNotesCompanion.insert(uid: 'note_keep', title: '駅', createdAt: 6, updatedAt: 6));
    final before = await snapshotOf(host.progress);
    final preview = await service.inspect(f);
    // Thư mục không rỗng chiếm đúng đường dẫn .bak → renameSync(progress.db → .bak) chắc chắn lỗi.
    final blocker = Directory('${host.progressFile.path}.bak')..createSync();
    File(p.join(blocker.path, 'x')).writeAsStringSync('x');

    await expectLater(service.restore(preview), throwsA(isA<BackupException>()));

    expect(await snapshotOf(host.progress), before, reason: 'DB hiện tại (kèm note_keep) phải còn nguyên');
    blocker.deleteSync(recursive: true);
  });

  group('từ chối file sao lưu xấu, DB hiện tại nguyên vẹn', () {
    Future<void> expectRejected(File bad, {String? mention}) async {
      final before = await snapshotOf(host.progress);
      final fileBefore = host.progressFile.readAsBytesSync().length;
      await expectLater(
        service.inspect(bad),
        throwsA(isA<BackupException>().having((e) => e.message, 'message', contains(mention ?? ''))),
      );
      expect(await snapshotOf(host.progress), before);
      expect(host.progressFile.readAsBytesSync().length, fileBefore);
      expect(work.existsSync() ? work.listSync().where((e) => p.basename(e.path).startsWith('restore_')) : [], isEmpty);
    }

    Future<List<int>> validDbBytes({String? sql}) async {
      final f = File(p.join(env.tmp.path, 'tmp_${DateTime.now().microsecondsSinceEpoch}.db'));
      final db = ProgressDatabase(NativeDatabase(f));
      await seed(db);
      if (sql != null) await db.customStatement(sql);
      await db.close();
      return f.readAsBytesSync();
    }

    final goodMeta = BackupMeta(
      backupVersion: 1,
      progressSchemaVersion: 1,
      createdAt: DateTime.utc(2026, 11, 1),
      appVersion: '1.0.0+1',
      cardCount: 0,
      attemptCount: 0,
      noteCount: 0,
    );

    test('không phải zip', () async {
      final f = File(p.join(env.tmp.path, 'x.jpbackup'))..writeAsStringSync('đây không phải zip');
      await expectRejected(f, mention: 'không phải bản sao lưu');
    });

    test('file rỗng / không tồn tại', () async {
      await expectRejected(File(p.join(env.tmp.path, 'none.jpbackup')), mention: 'Không đọc được');
    });

    test('thiếu meta.json', () async {
      await expectRejected(env.writeZip('a.jpbackup', {'progress.db': await validDbBytes()}), mention: 'cấu trúc');
    });

    test('có entry thừa', () async {
      final zip = env.writeZip('b.jpbackup', {
        'progress.db': await validDbBytes(),
        'meta.json': utf8.encode(goodMeta.toJsonString()),
        'extra.txt': [1],
      });
      await expectRejected(zip, mention: 'cấu trúc');
    });

    test('zip-slip', () async {
      final zip = env.writeZip('c.jpbackup', {
        'progress.db': await validDbBytes(),
        'meta.json': utf8.encode(goodMeta.toJsonString()),
        '../evil.txt': [1],
      });
      await expectRejected(zip, mention: 'không an toàn');
      expect(File(p.join(env.tmp.path, 'evil.txt')).existsSync(), isFalse);
    });

    test('meta.json không phải JSON / thiếu trường', () async {
      final db = await validDbBytes();
      await expectRejected(
        env.writeZip('d.jpbackup', {'progress.db': db, 'meta.json': utf8.encode('{oops')}),
        mention: 'JSON',
      );
      await expectRejected(
        env.writeZip('e.jpbackup', {
          'progress.db': db,
          'meta.json': utf8.encode('{"backup_version":1,"created_at":"2026-11-01T00:00:00Z"}'),
        }),
        mention: 'progress_schema_version',
      );
    });

    test('schema trong meta mới hơn app', () async {
      final meta = BackupMeta(
        backupVersion: 1,
        progressSchemaVersion: 99,
        createdAt: DateTime.utc(2026, 11, 1),
        appVersion: '9.0.0',
        cardCount: 0,
        attemptCount: 0,
        noteCount: 0,
      );
      final zip = env.writeZip('f.jpbackup', {
        'progress.db': await validDbBytes(),
        'meta.json': utf8.encode(meta.toJsonString()),
      });
      await expectRejected(zip, mention: 'mới hơn');
    });

    test('backup_version lạ', () async {
      final meta = jsonEncode({...goodMeta.toJson(), 'backup_version': 7});
      final zip = env.writeZip('g.jpbackup', {'progress.db': await validDbBytes(), 'meta.json': utf8.encode(meta)});
      await expectRejected(zip, mention: 'không được hỗ trợ');
    });

    test('progress.db có user_version mới hơn dù meta khai cũ', () async {
      final db = await validDbBytes(sql: 'PRAGMA user_version = 99');
      final zip = env.writeZip('h.jpbackup', {'progress.db': db, 'meta.json': utf8.encode(goodMeta.toJsonString())});
      await expectRejected(zip, mention: 'mới hơn');
    });

    test('progress.db không phải SQLite', () async {
      final zip = env.writeZip('i.jpbackup', {
        'progress.db': List.filled(2048, 0x42),
        'meta.json': utf8.encode(goodMeta.toJsonString()),
      });
      await expectRejected(zip, mention: 'SQLite');
    });

    test('progress.db thiếu bảng', () async {
      final db = await validDbBytes(sql: 'DROP TABLE personal_notes');
      final zip = env.writeZip('j.jpbackup', {'progress.db': db, 'meta.json': utf8.encode(goodMeta.toJsonString())});
      await expectRejected(zip, mention: 'thiếu bảng');
    });

    test('progress.db rỗng (user_version 0)', () async {
      final f = File(p.join(env.tmp.path, 'empty.db'));
      final empty = NativeDatabase(f);
      final db = ProgressDatabase(empty);
      await db.close(); // chưa chạy truy vấn nào → file SQLite rỗng
      final zip = env.writeZip('k.jpbackup', {
        'progress.db': f.existsSync() ? f.readAsBytesSync() : [],
        'meta.json': utf8.encode(goodMeta.toJsonString()),
      });
      await expectRejected(zip);
    });
  });

  test('recordBackupDone ghi last_backup_at theo Clock', () async {
    await service.recordBackupDone();
    expect(await host.progress.getSetting('last_backup_at'), env.clock.nowMs().toString());
  });

  test('appVersion khớp pubspec.yaml', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.substring('version:'.length).trim(), appVersion);
  });
}
