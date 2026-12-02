import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/audio/audio_player_service.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/content/study_models.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';
import 'package:path/path.dart' as p;

import 'learn_test_support.dart';
import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  late ContentRepository repo;

  setUp(() async {
    env = TestEnv.create();
    repo = ContentRepository(env.content);
    await env.importer.install(await env.buildSample());
  });
  tearDown(() async => env.dispose());

  group('ContentRepository', () {
    test('danh sách bài sắp theo order_index, kèm số mục', () async {
      final l = await repo.lessons();
      expect(l.map((e) => e.lesson.uid), ['n5s_l_01', 'n5s_l_02', 'n5s_l_03', 'n5s_l_04', 'n5s_l_05']);
      expect(l.first.vocabCount, 10);
      expect(l.first.grammarCount, 3);
      expect(l.fold<int>(0, (a, b) => a + b.vocabCount), 50);
      expect(l.fold<int>(0, (a, b) => a + b.kanjiCount), 20);
      expect(l.fold<int>(0, (a, b) => a + b.grammarCount), 10);
    });

    test('lọc theo gói và cấp JLPT', () async {
      expect(await repo.lessons(filter: const LessonFilter(jlptLevel: 'N5')), hasLength(5));
      expect(await repo.lessons(filter: const LessonFilter(jlptLevel: 'N3')), isEmpty);
      expect(await repo.lessons(filter: const LessonFilter(packId: 'n5_sample')), hasLength(5));
      expect(await repo.lessons(filter: const LessonFilter(packId: 'khong_co')), isEmpty);
    });

    test('gói bị tắt -> không có nội dung nào (bài, từ, ngữ pháp, bài tập)', () async {
      await env.content.setPackEnabled('n5_sample', false);
      expect(await repo.lessons(), isEmpty);
      expect(await repo.lessonContent('n5s_l_01'), isNull);
      expect(await repo.vocab('n5s_v_0001'), isNull);
      expect(await repo.kanji('n5s_k_0001'), isNull);
      expect(await repo.grammar('n5s_g_0001'), isNull);
      expect(await repo.exercisesForGrammar('n5s_g_0001'), isEmpty);
      await env.content.setPackEnabled('n5_sample', true);
      expect(await repo.lessons(), hasLength(5));
    });

    test('nội dung bài và chi tiết từ đủ trường', () async {
      final c = (await repo.lessonContent('n5s_l_01'))!;
      expect(c.vocabs, hasLength(10));
      expect(c.kanjis, hasLength(4));
      expect(c.grammars, hasLength(3));
      final v = (await repo.vocab('n5s_v_0001'))!;
      expect(v.row.word, '私');
      expect(v.row.reading, 'わたし');
      expect(v.row.pitch, 0);
      expect(v.row.hanViet, 'TƯ');
      expect(v.row.pos, 'Đại từ');
      expect(v.examples.single.jp, '{私|わたし}は{学生|がくせい}です。');
      expect(v.examples.single.audioRef, 'media/audio/n5s_v_0001_ex1.mp3');
      final k = (await repo.kanji('n5s_k_0001'))!;
      expect(k.onyomi, ['ニチ', 'ジツ']);
      expect(k.row.strokes, 4);
    });

    test('bài tập liên kết ngữ pháp: mcq + star_order, đúng đáp án', () async {
      final g1 = await repo.exercisesForGrammar('n5s_g_0001');
      expect(g1.single, isA<McqQuestion>());
      expect(g1.single.correctAnswer, 1);
      final g7 = await repo.exercisesForGrammar('n5s_g_0007');
      expect(g7.single, isA<StarOrderQuestion>());
      expect(g7.single.correctAnswer, 2);
      // Bài 1 có 3 mẫu ngữ pháp -> 3 câu bài tập (mcq); câu thi (exam_uid != null) không lẫn vào.
      final lesson1 = await repo.exercisesForLesson('n5s_l_01');
      expect(lesson1, hasLength(3));
      expect(lesson1.every((q) => q.examUid == null), isTrue);
      expect(await repo.exercisesForLesson('n5s_l_05'), hasLength(2));
    });
  });

  group('PackAudioPlayer', () {
    test('đường dẫn tuyệt đối = packDir(media_dir) + audio_path và phát được', () async {
      final fake = FakeAudioService();
      final player = PackAudioPlayer(storage: env.storage, service: fake);
      final pack = (await env.content.getPack('n5_sample'))!;
      final err = await player.play(pack.mediaDir, 'media/audio/n5s_v_0001.mp3');
      expect(err, isNull);
      expect(
        fake.played.single,
        p.normalize(p.join(env.storage.packDir(pack.mediaDir).path, 'media/audio/n5s_v_0001.mp3')),
      );
      expect(File(fake.played.single).existsSync(), isTrue);
    });

    test('file không tồn tại -> thông báo tiếng Việt, không ném, không gọi service', () async {
      final fake = FakeAudioService();
      final player = PackAudioPlayer(storage: env.storage, service: fake);
      final err = await player.play('n5_sample', 'media/audio/khong_co.mp3');
      expect(err, contains('Không tìm thấy file âm thanh'));
      expect(fake.played, isEmpty);
    });

    test('ref null/rỗng/thoát khỏi gói bị từ chối', () async {
      final fake = FakeAudioService();
      final player = PackAudioPlayer(storage: env.storage, service: fake);
      expect(await player.play('n5_sample', null), contains('chưa có âm thanh'));
      expect(await player.play('n5_sample', ''), contains('chưa có âm thanh'));
      expect(await player.play('n5_sample', '../x.mp3'), contains('không hợp lệ'));
      expect(await player.play('n5_sample', 'media/../../x.mp3'), contains('không hợp lệ'));
      expect(await player.play('n5_sample', '/etc/passwd'), contains('không hợp lệ'));
      expect(fake.played, isEmpty);
    });

    test('service lỗi -> thông báo tiếng Việt thay vì crash', () async {
      final fake = FakeAudioService()..failWith = const AudioPlayException('Lỗi giả lập');
      final player = PackAudioPlayer(storage: env.storage, service: fake);
      expect(await player.play('n5_sample', 'media/audio/n5s_v_0001.mp3'), 'Lỗi giả lập');
      fake.failWith = StateError('x');
      expect(await player.play('n5_sample', 'media/audio/n5s_v_0001.mp3'), contains('Không phát được'));
    });
  });

  group('SrsRepository & cài đặt', () {
    test('thêm thẻ 2 lần không trùng; addCards trả số thẻ mới', () async {
      final srs = SrsRepository(progress: env.progress, clock: env.clock);
      expect(await srs.addCard('n5s_v_0001', 'vocab'), isTrue);
      expect(await srs.addCard('n5s_v_0001', 'vocab'), isFalse);
      expect(await env.progress.countSrsCards(), 1);
      final card = (await env.progress.getSrsCard('n5s_v_0001'))!;
      expect(card.itemType, 'vocab');
      expect(card.state, 0);
      expect(card.dueAt, env.clock.nowMs());
      final added = await srs.addCards([(uid: 'n5s_v_0001', type: 'vocab'), (uid: 'n5s_v_0002', type: 'vocab')]);
      expect(added, 1);
      expect(await env.progress.countSrsCards(), 2);
      expect(await srs.watchCardUids().first, {'n5s_v_0001', 'n5s_v_0002'});
    });

    test('tự phát âm: mặc định bật, lưu và đọc lại từ app_settings', () async {
      final repo = SettingsRepository(env.progress);
      expect((await repo.load()).autoPlayAudio, isTrue);
      await repo.setAutoPlayAudio(false);
      expect((await repo.load()).autoPlayAudio, isFalse);
      expect(await env.progress.getSetting(SettingKeys.autoPlayAudio), '0');
      await repo.setAutoPlayAudio(true);
      expect((await repo.load()).autoPlayAudio, isTrue);
    });
  });
}
