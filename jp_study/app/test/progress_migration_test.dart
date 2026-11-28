import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/backup/backup_meta.dart';
import 'package:jpstudy/data/backup/backup_service.dart';
import 'package:jpstudy/data/backup/progress_db_host.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:path/path.dart' as p;

import 'support/progress_v1_fixture.dart';

class _Host implements ProgressDbHost {
  _Host(this.progressFile) : progress = ProgressDatabase(NativeDatabase(progressFile));

  @override
  final File progressFile;
  @override
  ProgressDatabase progress;

  @override
  Future<void> reopenProgress() async {
    progress = ProgressDatabase(NativeDatabase(progressFile));
  }
}

class _FixedClock implements Clock {
  @override
  DateTime now() => DateTime.utc(2026, 11, 28, 8);
}

Future<int> _userVersion(ProgressDatabase db) async =>
    (await db.customSelect('PRAGMA user_version').getSingle()).read<int>('user_version');

Future<Set<String>> _names(ProgressDatabase db, String type) async => {
  for (final r in await db.customSelect("SELECT name FROM sqlite_master WHERE type = '$type'").get())
    r.read<String>('name'),
};

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('jpstudy_mig2_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('progress.db v1 -> v2 (M6.1), nay mở bằng app v3 (M12)', () {
    test('DB v1 dựng thật: user_version = 1, chỉ có 7 bảng cũ, có dữ liệu', () async {
      final f = await createProgressV1File(File(p.join(tmp.path, 'v1.db')));
      final db = ProgressDatabaseV1(NativeDatabase(f));
      addTearDown(db.close);
      expect(await _userVersion(db), 1);
      final tables = await _names(db, 'table');
      expect(tables, isNot(contains('streak_freeze_days')));
      expect(tables, isNot(contains('activity_records')));
      expect(tables, isNot(contains('achievements')));
      expect((await dumpV1Tables(db))['srs_cards'], hasLength(3));
    });

    test('mở bằng app mới nhất (v3): dữ liệu cũ nguyên vẹn từng dòng, 3 bảng mới xuất hiện', () async {
      final f = await createProgressV1File(File(p.join(tmp.path, 'v1.db')));
      final old = ProgressDatabaseV1(NativeDatabase(f));
      final before = await dumpV1Tables(old);
      await old.close();

      final db = ProgressDatabase(NativeDatabase(f));
      addTearDown(db.close);
      expect(await db.getSetting('daily_new_cards'), '15'); // kích hoạt mở + migration
      expect(await _userVersion(db), 3);
      expect(await dumpV1Tables(db), before, reason: 'migration chỉ cộng dồn, không đổi dữ liệu cũ');
      expect(await _names(db, 'table'), containsAll(['streak_freeze_days', 'activity_records', 'achievements']));
      expect(await _names(db, 'index'), contains('idx_activity_kind_scope'));
      // Index cũ còn nguyên.
      expect(await _names(db, 'index'), containsAll(['idx_srs_due', 'idx_review_logs_item', 'idx_exam_attempts_exam']));
      // Truy cập qua lớp drift hiện hành vẫn đọc được thẻ cũ.
      final card = await db.getSrsCard('n5s_v_0001');
      expect((card!.state, card.reps, card.lapses, card.stability), (2, 6, 1, 12.5));
    });

    test('bảng mới ghi/đọc được sau khi nâng cấp', () async {
      final f = await createProgressV1File(File(p.join(tmp.path, 'v1.db')));
      final db = ProgressDatabase(NativeDatabase(f));
      addTearDown(db.close);

      await db.into(db.streakFreezeDays).insert(StreakFreezeDaysCompanion.insert(day: '2026-11-20', usedAt: 111));
      expect((await db.select(db.streakFreezeDays).getSingle()).day, '2026-11-20');
      await expectLater(
        db.into(db.streakFreezeDays).insert(StreakFreezeDaysCompanion.insert(day: '2026-11-20', usedAt: 222)),
        throwsA(anything),
        reason: 'day là khoá chính',
      );

      await db
          .into(db.activityRecords)
          .insert(
            ActivityRecordsCompanion.insert(
              kind: 'speed_match',
              scopeKey: 'pack:n5_sample',
              score: 12,
              maxScore: 0,
              durationMs: 60000,
              at: 5,
            ),
          );
      await db
          .into(db.activityRecords)
          .insert(
            ActivityRecordsCompanion.insert(
              kind: 'quick_session',
              scopeKey: 'all',
              score: 7,
              maxScore: 8,
              durationMs: 90000,
              at: 6,
            ),
          );
      final rows = await (db.select(db.activityRecords)..where((t) => t.kind.equals('speed_match'))).get();
      expect(rows.single.id, 1);
      expect((rows.single.score, rows.single.scopeKey), (12, 'pack:n5_sample'));

      await db.into(db.achievements).insert(AchievementsCompanion.insert(achievementId: 'streak_7', unlockedAt: 9));
      expect((await db.select(db.achievements).getSingle()).unlockedAt, 9);
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(AppSettingsCompanion(key: const Value('daily_card_goal'), value: const Value('60')));
      expect(await db.getSetting('daily_card_goal'), '60');
    });

    test('mở lại lần 2 không lỗi, không mất dữ liệu mới ghi (migration không chạy lại)', () async {
      final f = await createProgressV1File(File(p.join(tmp.path, 'v1.db')));
      var db = ProgressDatabase(NativeDatabase(f));
      await db.into(db.achievements).insert(AchievementsCompanion.insert(achievementId: 'a', unlockedAt: 1));
      await db.close();
      db = ProgressDatabase(NativeDatabase(f));
      addTearDown(db.close);
      expect(await _userVersion(db), 3);
      expect(await db.select(db.achievements).get(), hasLength(1));
      expect(await db.countSrsCards(), 3);
    });

    test('DB mới tạo (onCreate) có cùng tập bảng và index với DB nâng cấp từ v1', () async {
      final fresh = ProgressDatabase(NativeDatabase.memory());
      addTearDown(fresh.close);
      final f = await createProgressV1File(File(p.join(tmp.path, 'v1.db')));
      final upgraded = ProgressDatabase(NativeDatabase(f));
      addTearDown(upgraded.close);
      await upgraded.getSetting('x');
      expect(await _names(upgraded, 'table'), await _names(fresh, 'table'));
      expect(await _names(upgraded, 'index'), await _names(fresh, 'index'));
    });
  });

  group('khôi phục backup v1 trên app v3', () {
    File backupZip(File v1Db) {
      final meta = BackupMeta(
        backupVersion: backupFormatVersion,
        progressSchemaVersion: 1,
        createdAt: DateTime.utc(2026, 11, 1),
        appVersion: '0.9.0+1',
        cardCount: 3,
        attemptCount: 1,
        noteCount: 1,
      );
      final a = Archive()
        ..add(ArchiveFile.bytes('progress.db', v1Db.readAsBytesSync()))
        ..add(ArchiveFile.bytes('meta.json', utf8.encode(meta.toJsonString())));
      return File(p.join(tmp.path, 'v1.jpbackup'))..writeAsBytesSync(ZipEncoder().encodeBytes(a));
    }

    test('inspect nhận backup v1; restore → dữ liệu v1 nguyên vẹn + DB lên v3 + bảng mới dùng được', () async {
      final v1 = await createProgressV1File(File(p.join(tmp.path, 'src_v1.db')));
      final old = ProgressDatabaseV1(NativeDatabase(v1));
      final expected = await dumpV1Tables(old);
      await old.close();
      final zip = backupZip(v1);

      // App v2 hiện có dữ liệu khác hẳn, sẽ bị thay.
      final host = _Host(File(p.join(tmp.path, 'databases', 'progress.db'))..createSync(recursive: true));
      await host.progress.setSetting('daily_new_cards', '99');
      await host.progress
          .into(host.progress.streakFreezeDays)
          .insert(StreakFreezeDaysCompanion.insert(day: '2026-01-01', usedAt: 1));
      final service = BackupService(
        host: host,
        workDir: Directory(p.join(tmp.path, 'work')),
        clock: _FixedClock(),
        appVersion: '1.1.0+2',
      );

      final preview = await service.inspect(zip);
      expect(preview.meta.progressSchemaVersion, 1);
      expect((preview.meta.cardCount, preview.meta.attemptCount, preview.meta.noteCount), (3, 1, 1));
      await service.restore(preview);

      final db = host.progress;
      addTearDown(db.close);
      expect(await _userVersion(db), 3, reason: 'drift nâng schema khi mở lại DB đã khôi phục');
      expect(await dumpV1Tables(db), expected);
      expect(await db.select(db.streakFreezeDays).get(), isEmpty, reason: 'dữ liệu v2 cũ bị thay bởi backup');
      await db.into(db.achievements).insert(AchievementsCompanion.insert(achievementId: 'ok', unlockedAt: 1));
      expect(await db.select(db.achievements).get(), hasLength(1));
      expect(File('${host.progressFile.path}.bak').existsSync(), isTrue);
    });

    test('backup do app MỚI HƠN (schema 4) vẫn bị từ chối, DB hiện tại không đổi', () async {
      final v1 = await createProgressV1File(File(p.join(tmp.path, 'src_v1.db')));
      final meta = BackupMeta(
        backupVersion: backupFormatVersion,
        progressSchemaVersion: 4,
        createdAt: DateTime.utc(2026, 11, 1),
        appVersion: '9.0.0+1',
        cardCount: 0,
        attemptCount: 0,
        noteCount: 0,
      );
      final a = Archive()
        ..add(ArchiveFile.bytes('progress.db', v1.readAsBytesSync()))
        ..add(ArchiveFile.bytes('meta.json', utf8.encode(meta.toJsonString())));
      final zip = File(p.join(tmp.path, 'future.jpbackup'))..writeAsBytesSync(ZipEncoder().encodeBytes(a));
      final host = _Host(File(p.join(tmp.path, 'databases', 'progress.db'))..createSync(recursive: true));
      addTearDown(host.progress.close);
      final service = BackupService(
        host: host,
        workDir: Directory(p.join(tmp.path, 'work')),
        clock: _FixedClock(),
        appVersion: '1.1.0+2',
      );
      await expectLater(service.inspect(zip), throwsA(isA<BackupException>()));
    });
  });
}
