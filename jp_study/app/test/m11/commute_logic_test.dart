import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/audio/audio_player_service.dart';
import 'package:jpstudy/data/commute/commute_engine.dart';
import 'package:jpstudy/data/commute/commute_models.dart';
import 'package:jpstudy/data/commute/commute_player.dart';
import 'package:jpstudy/data/commute/commute_playlist_builder.dart';
import 'package:jpstudy/data/commute/commute_repository.dart';
import 'package:jpstudy/data/commute/sleep_timer.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/mistakes/mistake_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';

import '../learn/learn_test_support.dart';
import '../support/pack_fixtures.dart';
import 'commute_fakes.dart';

void main() {
  group('CommutePlaylistBuilder (M11.1)', () {
    CommuteItem item(String uid, {String? word, String? ex, String meaning = 'nghĩa', String type = 'vocab'}) =>
        CommuteItem(
          uid: uid,
          type: type,
          label: uid,
          meaningVi: meaning,
          mediaDir: 'd',
          wordAudioRef: word,
          exampleAudioRef: ex,
        );

    String? all(String dir, String? ref) => ref == null ? null : '/abs/$ref';

    test('đủ 4 bước: audio từ → nghỉ → TTS nghĩa → audio ví dụ', () {
      final p = buildCommutePlaylist([item('a', word: 'w.mp3', ex: 'e.mp3')], resolve: all);
      expect(p.entries.single.steps, [
        const AudioStep('/abs/w.mp3'),
        const GapStep(),
        const SpeakStep('nghĩa'),
        const AudioStep('/abs/e.mp3'),
      ]);
    });

    test('thiếu file audio từ: bỏ audio và khoảng nghỉ, còn TTS + ví dụ', () {
      String? onlyExample(String d, String? r) => r == 'e.mp3' ? '/abs/e.mp3' : null; // file từ không tồn tại
      final p = buildCommutePlaylist([item('a', word: 'w.mp3', ex: 'e.mp3')], resolve: onlyExample);
      expect(p.entries.single.steps, [const SpeakStep('nghĩa'), const AudioStep('/abs/e.mp3')]);
    });

    test('thiếu audio ví dụ: chỉ audio từ → nghỉ → TTS', () {
      final p = buildCommutePlaylist([item('a', word: 'w.mp3')], resolve: all);
      expect(p.entries.single.steps, [const AudioStep('/abs/w.mp3'), const GapStep(), const SpeakStep('nghĩa')]);
    });

    test('có audio từ nhưng không còn bước nào sau: không có khoảng nghỉ thừa', () {
      final p = buildCommutePlaylist([item('a', word: 'w.mp3', meaning: '  ')], resolve: all);
      expect(p.entries.single.steps, [const AudioStep('/abs/w.mp3')]);
    });

    test('mục không còn bước nào (không file, không nghĩa) bị bỏ; uid trùng chỉ giữ một', () {
      final p = buildCommutePlaylist([
        item('x', meaning: ''),
        item('a', word: 'w.mp3'),
        item('a', word: 'w.mp3'),
        item('b', ex: 'e.mp3'),
      ], resolve: all);
      expect([for (final e in p.entries) e.uid], ['a', 'b']);
    });

    test('thứ tự giữ nguyên đầu vào, kết quả lặp lại y hệt, tôn trọng giới hạn số mục', () {
      final items = [for (var i = 0; i < 10; i++) item('u$i', word: 'w$i.mp3')];
      final a = buildCommutePlaylist(items, resolve: all, maxEntries: 4);
      final b = buildCommutePlaylist(items, resolve: all, maxEntries: 4);
      expect([for (final e in a.entries) e.uid], ['u0', 'u1', 'u2', 'u3']);
      expect([for (final e in b.entries) e.uid], [for (final e in a.entries) e.uid]);
    });

    test('danh sách rỗng → playlist rỗng', () {
      expect(buildCommutePlaylist(const [], resolve: all).isEmpty, isTrue);
    });
  });

  group('chọn nguồn thuần', () {
    CommuteCard c(String uid, {String type = 'vocab', int lapses = 0, int due = 0}) =>
        CommuteCard(uid: uid, type: type, lapses: lapses, dueAt: due);

    test('hay quên: lapses ≥ 2 hoặc có trong Sổ lỗi sai; bỏ kanji/note; quên nhiều trước, hoà theo uid', () {
      final cards = [
        c('a', lapses: 1),
        c('b', lapses: 2),
        c('c', lapses: 5),
        c('d', lapses: 2),
        c('e', lapses: 0),
        c('k', type: 'kanji', lapses: 9),
        c('n', type: 'note', lapses: 9),
        c('g', type: 'grammar', lapses: 0),
      ];
      expect(pickForgetfulUids(cards, {'e', 'k'}), ['c', 'b', 'd', 'e']);
      expect(pickForgetfulUids(cards, {'g'}), ['c', 'b', 'd', 'g']);
    });

    test('đến hạn: dueAt ≤ now (biên bằng thì tính), sớm nhất trước, hoà theo uid, chỉ vocab/grammar', () {
      final cards = [
        c('b', due: 100),
        c('a', due: 100),
        c('z', due: 50),
        c('late', due: 101),
        c('k', type: 'kanji', due: 1),
      ];
      expect(pickDueUids(cards, 100), ['z', 'a', 'b']);
      expect(pickDueUids(cards, 49), isEmpty);
    });
  });

  group('giới hạn cài đặt', () {
    test('tốc độ kẹp 0.75–1.25, nghỉ kẹp 1–3 s', () {
      expect(clampCommuteSpeed(0.1), 0.75);
      expect(clampCommuteSpeed(9), 1.25);
      expect(clampCommuteSpeed(1.0), 1.0);
      expect(clampCommuteGap(const Duration(milliseconds: 200)), const Duration(seconds: 1));
      expect(clampCommuteGap(const Duration(seconds: 10)), const Duration(seconds: 3));
      expect(clampCommuteGap(defaultCommuteGap), defaultCommuteGap);
    });
  });

  group('SleepTimer (theo mốc Clock)', () {
    test('hết giờ khi Clock đi qua mốc; còn lại không âm; huỷ được', () {
      final clock = FixedClock(DateTime.utc(2026, 11, 28, 22));
      final t = SleepTimer(clock);
      expect(t.isActive, isFalse);
      expect(t.isExpired, isFalse);
      t.start(15);
      expect(t.remaining, const Duration(minutes: 15));
      clock.value = clock.value.add(const Duration(minutes: 14, seconds: 59));
      expect(t.isExpired, isFalse);
      clock.value = clock.value.add(const Duration(seconds: 1));
      expect(t.isExpired, isTrue, reason: 'đúng mốc là hết giờ');
      clock.value = clock.value.add(const Duration(hours: 1));
      expect(t.remaining, Duration.zero);
      t.cancel();
      expect(t.isExpired, isFalse);
      expect(t.remaining, isNull);
    });
  });

  group('CommuteEngine (M11.2)', () {
    late FakeCommuteOutput out;
    late FakeTts tts;
    late FixedClock clock;
    late CommuteEngine engine;

    CommuteEntry entry(String uid, List<CommuteStep> steps) =>
        CommuteEntry(uid: uid, title: 'T$uid', meaning: 'M$uid', steps: steps);

    setUp(() {
      out = FakeCommuteOutput();
      tts = FakeTts();
      clock = FixedClock(DateTime.utc(2026, 11, 28, 22));
      engine = CommuteEngine(output: out, tts: tts, clock: clock);
    });
    tearDown(() => engine.dispose());

    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

    test('chạy tuần tự các bước rồi báo đã nghe hết; TTS đọc nghĩa', () async {
      await engine.start(
        CommutePlaylist([
          entry('1', [const AudioStep('/a'), const SpeakStep('nghĩa 1'), const AudioStep('/b')]),
          entry('2', [const SpeakStep('nghĩa 2')]),
        ]),
      );
      await settle();
      expect(out.events.where((e) => e.startsWith('play:')), ['play:/a@1.0', 'play:/b@1.0']);
      expect(tts.spoken, ['nghĩa 1', 'nghĩa 2']);
      expect(engine.state.isActive, isFalse);
      expect(engine.state.finished, isTrue);
    });

    test('khoảng nghỉ chờ đúng độ dài đã đặt (kẹp tối thiểu 1 s)', () async {
      engine.setGap(const Duration(milliseconds: 10)); // bị kẹp lên 1 s
      final sw = Stopwatch()..start();
      await engine.start(
        CommutePlaylist([
          entry('1', [const AudioStep('/a'), const GapStep(), const SpeakStep('x')]),
        ]),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(tts.spoken, isEmpty, reason: 'chưa hết 1 s nghỉ');
      await Future<void>.delayed(const Duration(milliseconds: 900));
      expect(tts.spoken, ['x']);
      expect(sw.elapsed, greaterThanOrEqualTo(const Duration(seconds: 1)));
    });

    test('không có giọng vi-VN: bỏ bước TTS, đặt cờ ttsUnavailable, vẫn phát audio', () async {
      tts.vietnamese = false;
      await engine.start(
        CommutePlaylist([
          entry('1', [const SpeakStep('x'), const AudioStep('/b')]),
        ]),
      );
      await settle();
      expect(tts.spoken, isEmpty);
      expect(out.events.where((e) => e.startsWith('play:')), ['play:/b@1.0']);
    });

    test('cờ ttsUnavailable có trong state trong lúc phát', () async {
      tts.vietnamese = false;
      out.autoComplete = false;
      await engine.start(
        CommutePlaylist([
          entry('1', [const AudioStep('/a')]),
        ]),
      );
      expect(engine.state.ttsUnavailable, isTrue);
      expect(engine.state.entry?.meaning, 'M1');
    });

    test('file hỏng: bỏ qua bước lỗi, vẫn phát tiếp, không ném lỗi', () async {
      out.failPaths = {'/bad'};
      await engine.start(
        CommutePlaylist([
          entry('1', [const AudioStep('/bad'), const AudioStep('/ok')]),
        ]),
      );
      await settle();
      expect(out.events.where((e) => e.startsWith('play:')), ['play:/bad@1.0', 'play:/ok@1.0']);
      expect(engine.state.finished, isTrue);
    });

    test('next bỏ phần còn lại của mục hiện tại và sang mục kế', () async {
      out.autoComplete = false;
      await engine.start(
        CommutePlaylist([
          entry('1', [const AudioStep('/a1'), const SpeakStep('không đọc')]),
          entry('2', [const AudioStep('/a2')]),
        ]),
      );
      await settle();
      expect(engine.state.index, 0);
      await engine.next();
      await settle();
      expect(engine.state.index, 1);
      expect(tts.spoken, isEmpty, reason: 'phần còn lại của mục 1 bị bỏ');
      expect(out.events, contains('play:/a2@1.0'));
      out.finishCurrent();
      await settle();
      expect(engine.state.finished, isTrue);
    });

    test('pause/resume khi đang phát file: tạm dừng player, tiếp tục đúng chỗ, không phát lại', () async {
      out.autoComplete = false;
      await engine.start(
        CommutePlaylist([
          entry('1', [const AudioStep('/a'), const SpeakStep('sau')]),
        ]),
      );
      await settle();
      await engine.pause();
      expect(engine.state.phase, CommutePhase.paused);
      expect(out.events, contains('pause'));
      out.finishCurrent(); // file xong khi đang tạm dừng: bước TTS KHÔNG được chạy
      await settle();
      expect(tts.spoken, isEmpty);
      await engine.resume();
      await settle();
      expect(engine.state.phase, isNot(CommutePhase.paused));
      expect(tts.spoken, ['sau']);
      expect(out.events.where((e) => e.startsWith('play:')).length, 1);
    });

    test('hẹn giờ tắt: Clock đi qua mốc thì dừng và dừng cả tiếng; chưa tới mốc thì vẫn phát', () async {
      out.autoComplete = false;
      await engine.start(
        CommutePlaylist([
          entry('1', [const AudioStep('/a')]),
        ]),
      );
      engine.setSleepTimer(15);
      expect(engine.sleepRemaining, const Duration(minutes: 15));
      clock.value = clock.value.add(const Duration(minutes: 14));
      await engine.checkSleepTimer();
      expect(engine.state.isActive, isTrue);
      clock.value = clock.value.add(const Duration(minutes: 1));
      await engine.checkSleepTimer();
      expect(engine.state.isActive, isFalse);
      expect(engine.state.finished, isFalse, reason: 'dừng do hẹn giờ, không phải nghe hết');
      expect(out.events, contains('stop'));
      expect(engine.sleepRemaining, isNull, reason: 'hẹn giờ được huỷ sau khi dừng');
    });

    test('stop: về rảnh, dừng tiếng; setSpeed kẹp trong 0.75–1.25 và áp dụng cho bước kế', () async {
      engine.setSpeed(5);
      out.autoComplete = false;
      await engine.start(
        CommutePlaylist([
          entry('1', [const AudioStep('/a')]),
        ]),
      );
      await settle();
      expect(out.events, contains('play:/a@1.25'));
      await engine.stop();
      expect(engine.state.isActive, isFalse);
      expect(out.events.last, 'stop');
    });

    test('stopIfActive không làm gì khi rảnh và dừng khi đang chạy', () async {
      await engine.stopIfActive();
      expect(out.events, isEmpty);
      out.autoComplete = false;
      await engine.start(
        CommutePlaylist([
          entry('1', [const AudioStep('/a')]),
        ]),
      );
      await engine.stopIfActive();
      expect(engine.state.isActive, isFalse);
    });

    test('playlist rỗng không bắt đầu', () async {
      await engine.start(CommutePlaylist.empty);
      expect(engine.state.isActive, isFalse);
    });
  });

  group('CommuteRepository (đọc DB, KHÔNG ghi review_logs/srs_cards)', () {
    late TestEnv env;
    late CommuteRepository repo;
    late SrsRepository srs;

    setUp(() async {
      env = TestEnv.create();
      await env.importer.install(await env.buildSample());
      final content = ContentRepository(env.content);
      srs = SrsRepository(progress: env.progress, clock: env.clock);
      repo = CommuteRepository(
        progress: env.progress,
        content: content,
        mistakes: MistakeRepository(progress: env.progress, clock: env.clock, content: content, srs: srs),
        clock: env.clock,
      );
    });
    tearDown(() => env.dispose());

    Future<void> card(String uid, String type, {int lapses = 0, int? due}) => env.progress
        .into(env.progress.srsCards)
        .insert(
          SrsCardsCompanion.insert(
            itemUid: uid,
            itemType: type,
            dueAt: due ?? env.clock.nowMs(),
            createdAt: 0,
            lapses: Value(lapses),
          ),
        );

    test('nguồn Một bài học: từ vựng rồi ngữ pháp của bài, có audio từ', () async {
      final lesson = (await ContentRepository(env.content).lessons()).first.lesson.uid;
      final items = await repo.items(CommuteSource.lesson, lessonUid: lesson);
      expect(items, isNotEmpty);
      expect(items.first.type, 'vocab');
      expect(items.first.wordAudioRef, isNotNull);
      expect(await repo.items(CommuteSource.lesson, lessonUid: 'không_có'), isEmpty);
      expect(await repo.items(CommuteSource.lesson), isEmpty);
    });

    test('hay quên: lapses ≥ 2 hoặc trong Sổ lỗi sai chưa giải quyết; thẻ đã giải quyết thì không', () async {
      await card('n5s_v_0001', 'vocab', lapses: 3);
      await card('n5s_v_0002', 'vocab', lapses: 1);
      await card('n5s_v_0003', 'vocab');
      await card('n5s_v_0004', 'vocab');
      final m = MistakeRepository(
        progress: env.progress,
        clock: env.clock,
        content: ContentRepository(env.content),
        srs: srs,
      );
      await m.recordWrong(questionUid: 'q1', source: 'quiz', itemUids: ['n5s_v_0003']);
      await m.recordWrong(questionUid: 'q2', source: 'quiz', itemUids: ['n5s_v_0004']);
      await m.markResolved('q2');
      final uids = [for (final i in await repo.items(CommuteSource.forgetful)) i.uid];
      expect(uids, ['n5s_v_0001', 'n5s_v_0003']);
    });

    test('đến hạn: chỉ thẻ đã đến hạn; không ghi review_logs, không đổi srs_cards', () async {
      final now = env.clock.nowMs();
      await card('n5s_v_0001', 'vocab', due: now - 1000);
      await card('n5s_v_0002', 'vocab', due: now + 86400000);
      final cardsBefore = await env.progress.select(env.progress.srsCards).get();
      final logsBefore = await env.progress.select(env.progress.reviewLogs).get();
      final uids = [for (final i in await repo.items(CommuteSource.due)) i.uid];
      expect(uids, ['n5s_v_0001']);
      expect(await env.progress.select(env.progress.reviewLogs).get(), hasLength(logsBefore.length));
      final cardsAfter = await env.progress.select(env.progress.srsCards).get();
      expect(cardsAfter.map((c) => (c.itemUid, c.state, c.stability, c.dueAt, c.lapses)), [
        for (final c in cardsBefore) (c.itemUid, c.state, c.stability, c.dueAt, c.lapses),
      ]);
    });

    test('uid không còn trong gói (gói bị xoá) bị bỏ qua, không lỗi', () async {
      await card('khong_ton_tai', 'vocab', lapses: 4);
      expect(await repo.items(CommuteSource.forgetful), isEmpty);
    });

    test('playlist dựng từ gói thật chỉ chứa file tồn tại trên đĩa', () async {
      final lesson = (await ContentRepository(env.content).lessons()).first.lesson.uid;
      final items = await repo.items(CommuteSource.lesson, lessonUid: lesson);
      final player = PackAudioPlayer(storage: env.storage, service: FakeAudioService());
      final list = buildCommutePlaylist(
        items,
        resolve: (dir, r) => r != null && player.exists(dir, r) ? player.resolve(dir, r) : null,
      );
      final audio = [for (final e in list.entries) ...e.steps.whereType<AudioStep>()];
      expect(audio, isNotEmpty);
      for (final s in audio) {
        expect(File(s.path).existsSync(), isTrue, reason: s.path);
      }
    });
  });
}
