import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:async/async.dart' show StreamQueue;
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/content_db/content_database.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';
import 'package:path/path.dart' as p;

import 'support/pack_fixtures.dart';

Future<Set<String>> tableNames(GeneratedDatabase db) async {
  final rows = await db.customSelect("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'").get();
  return {for (final r in rows) r.read<String>('name')};
}

void main() {
  group('schema', () {
    test('content.db có đủ bảng §3.1', () async {
      final db = ContentDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      expect(await tableNames(db),
          {'packs', 'lessons', 'vocabs', 'kanjis', 'grammars', 'exams', 'passages', 'questions', 'dict_entries'});
    });

    test('progress.db có đủ bảng §3.2', () async {
      final db = ProgressDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      expect(await tableNames(db),
          {
            'srs_cards',
            'review_logs',
            'exam_sessions',
            'exam_attempts',
            'mistake_bank',
            'personal_notes',
            'app_settings',
            // v2 (M6)
            'streak_freeze_days',
            'activity_records',
            'achievements',
            // v3 (M12)
            'chat_sessions',
            'chat_messages',
          });
    });

    test('mọi bảng nội dung có pack_id (để xoá theo gói)', () async {
      final db = ContentDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      for (final t in contentTablesWithPack) {
        final cols = await db.customSelect('PRAGMA table_info($t)').get();
        expect(cols.map((c) => c.read<String>('name')), contains('pack_id'), reason: t);
      }
    });

    test('cột đúng đặc tả (packs, vocabs, questions, srs_cards)', () async {
      final c = ContentDatabase(NativeDatabase.memory());
      final g = ProgressDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await c.close();
        await g.close();
      });
      Future<Set<String>> cols(GeneratedDatabase db, String t) async =>
          {for (final r in await db.customSelect('PRAGMA table_info($t)').get()) r.read<String>('name')};
      expect(await cols(c, 'packs'), containsAll(['pack_id', 'name', 'version', 'pack_type', 'jlpt_level', 'source', 'drive_file_id', 'md5', 'is_enabled', 'size_bytes', 'media_dir', 'installed_at']));
      expect(await cols(c, 'vocabs'), containsAll(['uid', 'pack_id', 'lesson_uid', 'word', 'reading', 'pitch', 'han_viet', 'meaning_vi', 'pos', 'audio_path', 'examples_json']));
      expect(await cols(c, 'questions'), containsAll(['uid', 'pack_id', 'exam_uid', 'section_id', 'mondai_index', 'order_index', 'question_type', 'score_group', 'points', 'payload_json', 'explanation_vi', 'linked_uids_json']));
      expect(await cols(g, 'srs_cards'), containsAll(['item_uid', 'item_type', 'state', 'stability', 'difficulty', 'step', 'reps', 'lapses', 'due_at', 'last_review_at', 'created_at']));
      expect(await cols(g, 'exam_attempts'), containsAll(['exam_uid', 'mode', 'answers_json', 'group_scores_json', 'total_score', 'is_passed', 'failed_groups_json', 'duration_sec', 'taken_at']));
      expect(await cols(g, 'mistake_bank'), containsAll(['question_uid', 'source', 'item_uids_json', 'wrong_count', 'last_wrong_at', 'is_resolved']));
    });
  });

  group('DAO progress.db', () {
    late ProgressDatabase db;
    setUp(() => db = ProgressDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('app_settings: get/set/ghi đè/xoá/watch', () async {
      expect(await db.getSetting('k'), isNull);
      await db.setSetting('k', 'a');
      await db.setSetting('k', 'b');
      expect(await db.getSetting('k'), 'b');
      expect(await db.allSettings(), {'k': 'b'});
      final q = StreamQueue(db.watchSetting('k'));
      expect(await q.next, 'b');
      await db.setSetting('k', 'c');
      expect(await q.next, 'c');
      await q.cancel();
      await db.deleteSetting('k');
      expect(await db.getSetting('k'), isNull);
    });

    test('srs_cards: thêm 2 lần không trùng; giờ đi qua Clock', () async {
      final clock = FixedClock(DateTime.utc(2026, 11, 26, 8));
      final now = clock.nowMs();
      expect(now, DateTime.utc(2026, 11, 26, 8).millisecondsSinceEpoch);
      final card = SrsCardsCompanion.insert(itemUid: 'n5s_v_0001', itemType: 'vocab', dueAt: now, createdAt: now);
      expect(await db.addSrsCardIfAbsent(card), isTrue);
      expect(await db.addSrsCardIfAbsent(card), isFalse);
      expect(await db.countSrsCards(), 1);
      final row = (await db.getSrsCard('n5s_v_0001'))!;
      expect(row.state, 0);
      expect(row.dueAt, now);
      expect(row.lastReviewAt, isNull);
    });

    test('review_logs, mistake_bank, personal_notes, exam_* nhận bản ghi mặc định', () async {
      await db.into(db.reviewLogs).insert(ReviewLogsCompanion.insert(itemUid: 'u', rating: 3, reviewedAt: 1));
      final log = await db.select(db.reviewLogs).getSingle();
      expect(log.isCram, isFalse);
      expect(log.durationMs, 0);
      await db.into(db.mistakeBank).insert(MistakeBankCompanion.insert(questionUid: 'q', source: 'exam', lastWrongAt: 5));
      expect((await db.select(db.mistakeBank).getSingle()).isResolved, isFalse);
      await db.into(db.personalNotes).insert(PersonalNotesCompanion.insert(uid: 'note_1', title: 't', createdAt: 1, updatedAt: 1));
      await db.into(db.examSessions).insert(ExamSessionsCompanion.insert(examUid: 'e', mode: 'real', updatedAt: 1));
      expect((await db.select(db.examSessions).getSingle()).status, 'in_progress');
      await db.into(db.examAttempts).insert(ExamAttemptsCompanion.insert(
          examUid: 'e', mode: 'real', answersJson: '{}', groupScoresJson: '{}', totalScore: 100, isPassed: true, durationSec: 60, takenAt: 1));
      expect((await db.select(db.examAttempts).getSingle()).failedGroupsJson, '[]');
    });
  });

  group('DAO content.db', () {
    test('setPackEnabled / enabledPackIds / deletePackData', () async {
      final db = ContentDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      Future<void> addPack(String id) => db.into(db.packs).insert(PacksCompanion.insert(
          packId: id, name: id, version: '1.0.0', packType: 'course_pack', source: 'local', sizeBytes: 1, mediaDir: id, installedAt: 1));
      await addPack('a');
      await addPack('b');
      await db.into(db.lessons).insert(LessonsCompanion.insert(uid: 'a_l1', packId: 'a', title: 'L', orderIndex: 1));
      await db.into(db.lessons).insert(LessonsCompanion.insert(uid: 'b_l1', packId: 'b', title: 'L', orderIndex: 1));
      expect(await db.enabledPackIds(), unorderedEquals(['a', 'b']));
      await db.setPackEnabled('a', false);
      expect(await db.enabledPackIds(), ['b']);
      expect(await db.uidsOwnedByOtherPacks('a', ['a_l1', 'b_l1', 'zzz']), {'b_l1': 'b'});
      await db.transaction(() => db.deletePackData('a'));
      expect((await db.allPacks()).map((r) => r.packId), ['b']);
      expect(await db.select(db.lessons).get(), hasLength(1));
    });
  });

  group('2 file SQLite riêng biệt trên đĩa', () {
    test('mở lại giữ dữ liệu; content.db và progress.db là 2 file khác nhau', () async {
      final dir = Directory.systemTemp.createTempSync('jpstudy_db_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final cf = File(p.join(dir.path, 'content.db')), pf = File(p.join(dir.path, 'progress.db'));

      var content = ContentDatabase(NativeDatabase(cf));
      var progress = ProgressDatabase(NativeDatabase(pf));
      await content.into(content.lessons).insert(LessonsCompanion.insert(uid: 'x', packId: 'p', title: 'T', orderIndex: 1));
      await progress.setSetting(SettingKeys.showFurigana, '0');
      await content.close();
      await progress.close();

      expect(cf.existsSync() && pf.existsSync(), isTrue);
      expect(cf.path, isNot(pf.path));

      content = ContentDatabase(NativeDatabase(cf));
      progress = ProgressDatabase(NativeDatabase(pf));
      addTearDown(content.close);
      addTearDown(progress.close);
      expect(await content.select(content.lessons).get(), hasLength(1));
      expect(await tableNames(content), isNot(contains('srs_cards')));
      expect(await tableNames(progress), isNot(contains('lessons')));
      final s = await SettingsRepository(progress).load();
      expect(s.showFurigana, isFalse);
    });

    test('migration progress.db chỉ cộng dồn: nâng schemaVersion không làm mất dữ liệu người dùng', () async {
      final dir = Directory.systemTemp.createTempSync('jpstudy_mig_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final f = File(p.join(dir.path, 'progress.db'));

      var db = ProgressDatabase(NativeDatabase(f));
      await db.addSrsCardIfAbsent(SrsCardsCompanion.insert(itemUid: 'u1', itemType: 'vocab', dueAt: 1000, createdAt: 1000));
      await db.setSetting('daily_new_cards', '15');
      expect((await db.customSelect('PRAGMA user_version').getSingle()).read<int>('user_version'), 3);
      await db.close();

      // Mở lại bằng "app phiên bản sau" (schemaVersion 4) dùng đúng chiến lược migration của production.
      final next = _ProgressV4(NativeDatabase(f));
      addTearDown(next.close);
      expect(await next.getSrsCard('u1'), isNotNull, reason: 'dữ liệu người dùng phải còn nguyên sau nâng cấp');
      expect(await next.getSetting('daily_new_cards'), '15');
      expect((await next.customSelect('PRAGMA user_version').getSingle()).read<int>('user_version'), 4);
      expect(await tableNames(next), contains('srs_cards'));
    });
  });
}

/// Giả lập bản app sau tăng schemaVersion; migration lấy từ ProgressDatabase (production).
class _ProgressV4 extends ProgressDatabase {
  _ProgressV4(super.e);

  @override
  int get schemaVersion => 4;
}
