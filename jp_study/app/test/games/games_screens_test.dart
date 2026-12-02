import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/app/app.dart';
import 'package:jpstudy/app/m6_providers.dart';
import 'package:jpstudy/app/m9_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/games/boss.dart';
import 'package:jpstudy/data/games/game_content_repository.dart';
import 'package:jpstudy/data/games/conj_question.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';
import 'package:jpstudy/features/games/game_tokens.dart';
import 'package:jpstudy/data/games/kanji_wall.dart';

import '../learn/learn_test_support.dart';
import '../support/fake_feedback.dart';
import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  late FakeFeedbackService feedback;

  setUp(() {
    env = TestEnv.create();
    feedback = FakeFeedbackService();
  });
  tearDown(() async => env.dispose());

  Future<void> pumpApp(WidgetTester tester) async {
    // Màn cao để lưới/danh sách dựng đủ ô (GridView/ListView chỉ dựng phần nhìn thấy).
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appEnvProvider.overrideWithValue(appEnvFor(env)),
          audioPlayerServiceProvider.overrideWithValue(FakeAudioService()),
          feedbackServiceProvider.overrideWithValue(feedback),
          gameRandomProvider.overrideWithValue(Random(1)),
        ],
        child: const JpStudyApp(),
      ),
    );
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 700));
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await pumpUntil(tester, find.byKey(ValueKey(key)));
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  Future<T> db<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

  Future<void> addSrs(WidgetTester tester, String uid, String type, {int state = 0, double stability = 0}) => db(
    tester,
    () => env.progress
        .into(env.progress.srsCards)
        .insert(
          SrsCardsCompanion.insert(
            itemUid: uid,
            itemType: type,
            state: Value(state),
            stability: Value(stability),
            dueAt: 0,
            createdAt: 0,
          ),
        ),
  );

  Future<List<SrsCardRow>> srsRows(WidgetTester tester) => db(
    tester,
    () async =>
        (await env.progress.select(env.progress.srsCards).get())..sort((a, b) => a.itemUid.compareTo(b.itemUid)),
  );

  Future<void> addAllItemsToSrs(WidgetTester tester) async {
    final types = await db(tester, () => ContentRepository(env.content).enabledItemTypes());
    for (final e in types.entries) {
      await addSrs(tester, e.key, e.value);
    }
  }

  /// Chờ widget kết quả hiện ra sau khi trò chơi tự kết thúc theo Clock.
  Future<void> advanceAndFinish(WidgetTester tester, Duration d) async {
    env.clock.value = env.clock.value.add(d);
    await tester.pump(const Duration(milliseconds: 300));
    await pumpUntil(tester, find.byKey(const ValueKey('game_result')));
  }

  group('Bức tường Kanji', () {
    testWidgets('lưới Kanji tô màu theo SRS; tóm tắt x/y; Home hiện dòng Kanji; bấm ô mở chi tiết', (tester) async {
      await installSample(tester, env);
      await addSrs(tester, 'n5s_k_0001', 'kanji', state: SrsStates.review, stability: 40);
      await addSrs(tester, 'n5s_k_0002', 'kanji', state: SrsStates.review, stability: 10);
      await addSrs(tester, 'n5s_k_0003', 'kanji', state: SrsStates.learning, stability: 1);
      final before = await srsRows(tester);
      await pumpApp(tester);

      await pumpUntil(tester, find.text('Kanji: 2/20 chữ đã nhớ'));
      expect(find.byKey(const ValueKey('pack_kanji_n5_sample')), findsOneWidget);

      await tapKey(tester, 'home_kanji_wall');
      await pumpUntil(tester, find.byKey(const ValueKey('wall_summary')));
      expect(tester.widget<Text>(find.byKey(const ValueKey('wall_summary'))).data, 'Kanji: 2/20 chữ đã nhớ');

      final scheme = Theme.of(tester.element(find.byKey(const ValueKey('wall_summary')))).colorScheme;
      Color colorOf(String uid) => tester.widget<Material>(find.byKey(ValueKey('wall_tile_$uid'))).color!;
      expect(colorOf('n5s_k_0001'), GameColors.tier(KanjiTier.mastered, scheme));
      expect(colorOf('n5s_k_0002'), GameColors.tier(KanjiTier.recalled, scheme));
      expect(colorOf('n5s_k_0003'), GameColors.tier(KanjiTier.learning, scheme));
      expect(colorOf('n5s_k_0004'), GameColors.tier(KanjiTier.unseen, scheme));

      await tapKey(tester, 'wall_tile_n5s_k_0001');
      await pumpUntil(tester, find.byType(Scaffold));
      expect(find.byKey(const ValueKey('wall_summary')), findsNothing, reason: 'đã sang màn chi tiết Kanji');
      expect(await srsRows(tester), before, reason: 'Bức tường chỉ đọc srs_cards');
      await finish(tester);
    });

    testWidgets('lối vào từ màn Học; chưa có Kanji → thông báo', (tester) async {
      await pumpApp(tester);
      await tapKey(tester, 'home_learn');
      await tapKey(tester, 'learn_kanji_wall');
      await pumpUntil(tester, find.byKey(const ValueKey('wall_empty')));
      await finish(tester);
    });

    test('màu đọc được ở cả sáng và tối: tương phản chữ/nền ≥ 4.5', () {
      double lum(Color c) => c.computeLuminance();
      double contrast(Color a, Color b) {
        final l1 = lum(a), l2 = lum(b);
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05);
      }

      for (final b in [Brightness.light, Brightness.dark]) {
        final scheme = ColorScheme.fromSeed(seedColor: Colors.indigo, brightness: b);
        for (final t in KanjiTier.values) {
          final bg = GameColors.tier(t, scheme);
          expect(contrast(bg, GameColors.onColor(bg)), greaterThanOrEqualTo(4.5), reason: '$t $b');
        }
        // 4 mức phải phân biệt được với nhau.
        expect({for (final t in KanjiTier.values) GameColors.tier(t, scheme)}, hasLength(4));
      }
    });
  });

  group('Ghép Kanji 60 giây', () {
    testWidgets('ít hơn 6 chữ → báo cần học thêm, không có nút bắt đầu', (tester) async {
      await installSample(tester, env);
      await pumpApp(tester);
      await tapKey(tester, 'home_kanji60');
      await pumpUntil(tester, find.byKey(const ValueKey('speed_need_more')));
      expect(find.byKey(const ValueKey('speed_start')), findsNothing);
      await finish(tester);
    });

    testWidgets(
      'chơi: ghép đúng 1 bảng; hết 60 s theo Clock → kết quả, lưu kỷ lục, "Kỷ lục mới!"; không ghi srs_cards',
      (tester) async {
        await installSample(tester, env);
        for (var i = 1; i <= 7; i++) {
          await addSrs(tester, 'n5s_k_${i.toString().padLeft(4, '0')}', 'kanji');
        }
        final before = await srsRows(tester);
        final kanji = await db(tester, () => env.content.select(env.content.kanjis).get());
        final labelOf = {for (final k in kanji) k.character: k.hanViet ?? k.meaningVi};

        await pumpApp(tester);
        await tapKey(tester, 'home_kanji60');
        await tapKey(tester, 'speed_start');
        expect(tester.widget<Text>(find.byKey(const ValueKey('speed_timer'))).data, '60s');

        // Ghép đủ 6 cặp của bảng đầu: tìm ô Kanji rồi ô nghĩa tương ứng theo nội dung hiển thị.
        String textAt(int i) => tester
            .widget<Text>(find.descendant(of: find.byKey(ValueKey('speed_tile_$i')), matching: find.byType(Text)))
            .data!;
        final texts = [for (var i = 0; i < 12; i++) textAt(i)];
        for (var i = 0; i < 12; i++) {
          final label = labelOf[texts[i]];
          if (label == null) continue;
          final j = texts.indexOf(label);
          await tester.tap(find.byKey(ValueKey('speed_tile_$i')));
          await tester.pump();
          await tester.tap(find.byKey(ValueKey('speed_tile_$j')));
          await tester.pump();
        }
        expect(tester.widget<Text>(find.byKey(const ValueKey('speed_score'))).data, 'Cặp đúng: 6');
        expect(feedback.count('correct'), 6);

        // 45 giây trôi qua (không có tick nào ở giữa vẫn đúng): còn 15 s.
        env.clock.value = env.clock.value.add(const Duration(seconds: 45));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.widget<Text>(find.byKey(const ValueKey('speed_timer'))).data, '15s');

        await advanceAndFinish(tester, const Duration(seconds: 20));
        expect(tester.widget<Text>(find.byKey(const ValueKey('game_score'))).data, '6 cặp');
        expect(find.byKey(const ValueKey('game_new_record')), findsOneWidget);
        final recs = await db(tester, () => env.progress.select(env.progress.activityRecords).get());
        expect([for (final r in recs) (r.kind, r.scopeKey, r.score)], [('speed_match', 'all', 6)]);
        expect(await srsRows(tester), before, reason: 'không đụng FSRS');

        // Chơi lại với điểm thấp hơn → không có "Kỷ lục mới!", có kỷ lục cũ.
        await tapKey(tester, 'speed_again');
        await tapKey(tester, 'speed_start');
        await advanceAndFinish(tester, const Duration(seconds: 61));
        expect(tester.widget<Text>(find.byKey(const ValueKey('game_score'))).data, '0 cặp');
        expect(find.byKey(const ValueKey('game_new_record')), findsNothing);
        expect(tester.widget<Text>(find.byKey(const ValueKey('game_best'))).data, 'Kỷ lục cũ: 6 cặp');
        await finish(tester);
      },
    );
  });

  group('Chia thể 60 giây', () {
    ConjWord wordFor(List<ConjWord> words, String prompt, ConjForm f) =>
        words.firstWhere((w) => '${conjBaseText(w, f)} → ${f.label} ?' == prompt);

    testWidgets('chọn thể て; đúng +1; sai → Sổ lỗi sai conj:*; hết giờ theo Clock; làm lại từ Sổ lỗi sai', (
      tester,
    ) async {
      await installSample(tester, env);
      final words = await db(tester, () => GameContentRepository(env.content).conjWords());
      await pumpApp(tester);
      await tapKey(tester, 'home_conj60');
      await tapKey(tester, 'conj_form_te');
      await tapKey(tester, 'conj_start');
      expect(tester.widget<Text>(find.byKey(const ValueKey('conj_timer'))).data, '60s');

      String prompt() => tester.widget<Text>(find.byKey(const ValueKey('conj_prompt'))).data!;
      int optionIndex(bool correct) {
        final w = wordFor(words, prompt(), ConjForm.te);
        final answer = conjugate(w.word, w.cls, ConjForm.te)!;
        for (var i = 0; i < 4; i++) {
          final t = ((tester.widget<OutlinedButton>(find.byKey(ValueKey('conj_option_$i'))).child) as Text).data;
          if ((t == answer) == correct) return i;
        }
        fail('không tìm thấy lựa chọn');
      }

      final firstWord = wordFor(words, prompt(), ConjForm.te);
      await tester.tap(find.byKey(ValueKey('conj_option_${optionIndex(true)}')));
      await tester.pump();
      expect(tester.widget<Text>(find.byKey(const ValueKey('conj_score'))).data, 'Đúng: 1');
      expect(find.text('Đúng!'), findsOneWidget);

      final secondWord = wordFor(words, prompt(), ConjForm.te);
      expect(secondWord.vocabUid, isNot(firstWord.vocabUid), reason: 'không lặp liền kề');
      await tester.tap(find.byKey(ValueKey('conj_option_${optionIndex(false)}')));
      await tester.pump();
      expect(tester.widget<Text>(find.byKey(const ValueKey('conj_score'))).data, 'Đúng: 1');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

      final uid = conjQuestionUid(secondWord.vocabUid, ConjForm.te);
      final row = (await db(tester, () => env.progress.select(env.progress.mistakeBank).get())).single;
      expect((row.questionUid, row.source, row.wrongCount), (uid, 'drill', 1));
      expect(row.itemUidsJson, '["${secondWord.vocabUid}"]');

      await advanceAndFinish(tester, const Duration(seconds: 61));
      expect(tester.widget<Text>(find.byKey(const ValueKey('game_score'))).data, '1 câu đúng');
      expect(find.byKey(const ValueKey('game_new_record')), findsOneWidget);
      final recs = await db(tester, () => env.progress.select(env.progress.activityRecords).get());
      expect([for (final r in recs) (r.kind, r.scopeKey, r.score, r.maxScore)], [('conj_blitz', 'form:te', 1, 2)]);

      // Sổ lỗi sai dựng lại được câu conj:* và làm lại đúng thì đã giải quyết.
      await tester.pageBack();
      await settle(tester);
      await tapKey(tester, 'home_mistakes');
      await pumpUntil(tester, find.byKey(ValueKey('mistake_$uid')));
      expect(find.byKey(const ValueKey('mistake_gone')), findsNothing);
      expect(find.textContaining('Chia thể · sai 1 lần'), findsOneWidget);
      await tapKey(tester, 'retry_$uid');
      await pumpUntil(tester, find.byKey(const ValueKey('option_0')));
      final answer = conjugate(secondWord.word, secondWord.cls, ConjForm.te)!;
      await tester.tap(find.widgetWithText(OutlinedButton, answer));
      await settle(tester);
      final after = (await db(tester, () => env.progress.select(env.progress.mistakeBank).get())).single;
      expect(after.isResolved, isTrue);
      await finish(tester);
    });

    testWidgets('chưa có từ chia được → báo, không có nút bắt đầu', (tester) async {
      await pumpApp(tester);
      await tapKey(tester, 'home_conj60');
      await pumpUntil(tester, find.byKey(const ValueKey('conj_need_more')));
      expect(find.byKey(const ValueKey('conj_start')), findsNothing);
      await finish(tester);
    });
  });

  group('Đấu Boss', () {
    Future<void> openBoss(WidgetTester tester) async {
      await pumpApp(tester);
      await tapKey(tester, 'home_learn');
      await tapKey(tester, 'boss_n5_sample_1');
    }

    testWidgets('danh sách bài nhóm theo cụm, giữ key bài cũ; Boss khoá khi chưa đủ 80%', (tester) async {
      await installSample(tester, env);
      await pumpApp(tester);
      await tapKey(tester, 'home_learn');
      await pumpUntil(tester, find.byKey(const ValueKey('boss_n5_sample_1')));
      for (var n = 1; n <= 5; n++) {
        expect(find.byKey(ValueKey('lesson_n5s_l_0$n')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('cluster_n5_sample_1')), findsOneWidget);
      expect(find.textContaining('Khoá · 0/80 mục'), findsOneWidget);

      await tapKey(tester, 'boss_n5_sample_1');
      await pumpUntil(tester, find.byKey(const ValueKey('boss_locked')));
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('boss_start'))).onPressed, isNull);
      await finish(tester);
    });

    testWidgets('đủ 80% mở khoá; trả lời đúng hết → chinh phục, lưu activity_records; sai hết → chưa đạt', (
      tester,
    ) async {
      await installSample(tester, env);
      await addAllItemsToSrs(tester);
      final before = await srsRows(tester);
      await openBoss(tester);
      await pumpUntil(tester, find.byKey(const ValueKey('boss_ready')));
      expect(find.text('Đã đưa vào ôn tập: 80/80 mục (100%)'), findsOneWidget);

      final container = ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('boss_start'))));
      final questions = await db(
        tester,
        () => container.read(bossQuestionsProvider((packId: 'n5_sample', index: 1)).future),
      );
      expect(questions, hasLength(bossQuestionCount));

      await tapKey(tester, 'boss_start');
      Future<void> playAll({required bool correct}) async {
        for (final q in questions) {
          switch (q) {
            case McqQuestion():
              final i = correct ? q.correctIndex : (q.correctIndex + 1) % q.options.length;
              await pumpUntil(tester, find.byKey(ValueKey('option_$i')));
              await tester.ensureVisible(find.byKey(ValueKey('option_$i')));
              await tester.tap(find.byKey(ValueKey('option_$i')));
            case StarOrderQuestion():
              final order = correct ? q.correctOrder : q.correctOrder.reversed.toList();
              for (final p in order) {
                await pumpUntil(tester, find.byKey(ValueKey('piece_$p')));
                await tester.ensureVisible(find.byKey(ValueKey('piece_$p')));
                await tester.tap(find.byKey(ValueKey('piece_$p')));
                await tester.pump();
              }
              await tester.ensureVisible(find.byKey(const ValueKey('check_button')));
              await tester.tap(find.byKey(const ValueKey('check_button')));
            default:
              fail('kiểu câu không hỗ trợ');
          }
          await tester.pump(const Duration(milliseconds: 100));
          await tapKey(tester, 'boss_next');
        }
        await pumpUntil(tester, find.byKey(const ValueKey('game_result')));
      }

      await playAll(correct: true);
      expect(tester.widget<Text>(find.byKey(const ValueKey('game_score'))).data, '15/15 (100%)');
      expect(find.text('Đã chinh phục Phần 1!'), findsOneWidget);
      var recs = await db(tester, () => env.progress.select(env.progress.activityRecords).get());
      expect([for (final r in recs) (r.kind, r.scopeKey, r.score, r.maxScore)], [('boss', 'boss:n5_sample:1', 15, 15)]);
      expect(feedback.count('sessionDone'), 1);

      await tapKey(tester, 'boss_again');
      await pumpUntil(tester, find.byKey(const ValueKey('boss_conquered')));
      await tapKey(tester, 'boss_start');
      await playAll(correct: false);
      expect(find.textContaining('Chưa đạt'), findsOneWidget);
      recs = await db(tester, () => env.progress.select(env.progress.activityRecords).get());
      expect(recs, hasLength(2));
      expect(recs.last.score, lessThan(12));
      // Đề tất định: lần 2 cùng bộ câu; câu sai vào Sổ lỗi sai với source quiz (câu gốc).
      final mistakes = await db(tester, () => env.progress.select(env.progress.mistakeBank).get());
      expect(mistakes, isNotEmpty);
      expect({for (final m in mistakes) m.source}, {'quiz'});
      expect(await srsRows(tester), before, reason: 'Boss không ghi srs_cards');
      await finish(tester);
    });
  });
}
