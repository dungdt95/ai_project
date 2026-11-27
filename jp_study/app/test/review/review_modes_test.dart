import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';
import 'package:jpstudy/data/srs/review_card_plan.dart';
import 'package:jpstudy/data/srs/review_mode.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';
import 'package:jpstudy/features/review/review_session_screen.dart';

import '../learn/learn_test_support.dart';
import '../support/fake_feedback.dart';
import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  late FakeAudioService audio;
  late FakeFeedbackService feedback;

  setUp(() {
    env = TestEnv.create();
    audio = FakeAudioService();
    feedback = FakeFeedbackService();
  });
  tearDown(() async => env.dispose());

  Future<T> db<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

  Future<void> addCard(WidgetTester tester, String uid, String type, {int reps = 0}) => db(
    tester,
    () => env.progress.addSrsCardIfAbsent(
      SrsCardsCompanion.insert(
        itemUid: uid,
        itemType: type,
        dueAt: 0,
        createdAt: 0,
        state: Value(reps == 0 ? SrsStates.newCard : SrsStates.review),
        reps: Value(reps),
        stability: Value(reps == 0 ? 0 : 3),
        difficulty: Value(reps == 0 ? 0 : 5),
        lastReviewAt: Value(reps == 0 ? null : env.clock.now().millisecondsSinceEpoch - 3 * 86400000),
      ),
    ),
  );

  Future<void> pumpReview(
    WidgetTester tester, {
    AppSettingsData settings = const AppSettingsData(),
    bool cram = false,
  }) async {
    await installSample(tester, env);
    await tester.pumpWidget(
      providerScope(
        appEnvFor(env, settings: settings),
        audio,
        MaterialApp(home: ReviewSessionScreen(cram: cram)),
        feedback: feedback,
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await pumpUntil(tester, find.byKey(ValueKey(key)));
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  bool enabled(WidgetTester tester, String key) =>
      tester.widget<FilledButton>(find.byKey(ValueKey(key))).onPressed != null;

  Future<List<SrsCardRow>> cards(WidgetTester tester) =>
      db(tester, () => env.progress.select(env.progress.srsCards).get());

  group('chọn chế độ trên dữ liệu gói mẫu (CardPlan)', () {
    Future<CardPlan> vocabPlan(
      WidgetTester tester,
      String uid,
      int reps, {
      bool modes = true,
      bool typing = false,
      bool audioOk = true,
    }) async {
      await installSample(tester, env);
      final v = (await db(tester, () => ContentRepository(env.content).vocab(uid)))!;
      return planVocab(
        v,
        uid: uid,
        reps: reps,
        modesEnabled: modes,
        typingEnabled: typing,
        audioExists: (_, _) => audioOk,
      );
    }

    testWidgets('食べる đã chia trong câu ví dụ → cloze che cả {食|た}べます', (tester) async {
      final p = await vocabPlan(tester, 'n5s_v_0028', 2);
      expect(p.mode, ReviewMode.cloze);
      expect(p.cloze!.answer, '{食|た}べます');
      expect(p.hint, isNotEmpty);
      await finish(tester);
    });

    testWidgets('reps 4: listen khi có file audio; thiếu file → flip', (tester) async {
      expect((await vocabPlan(tester, 'n5s_v_0021', 4)).mode, ReviewMode.listen);
      expect((await vocabPlan(tester, 'n5s_v_0021', 4, audioOk: false)).mode, ReviewMode.flip);
      await finish(tester);
    });

    testWidgets('tắt review_modes_enabled → flip; reps thấp → flip', (tester) async {
      expect((await vocabPlan(tester, 'n5s_v_0028', 2, modes: false)).mode, ReviewMode.flip);
      expect((await vocabPlan(tester, 'n5s_v_0028', 1)).mode, ReviewMode.flip);
      await finish(tester);
    });

    testWidgets('mọi từ vựng/ngữ pháp trong gói mẫu dựng được kế hoạch, không ném lỗi', (tester) async {
      await installSample(tester, env);
      final repo = ContentRepository(env.content);
      var clozeVocab = 0;
      await db(tester, () async {
        for (var i = 1; i <= 50; i++) {
          final uid = 'n5s_v_${i.toString().padLeft(4, '0')}';
          final v = (await repo.vocab(uid))!;
          final p = planVocab(
            v,
            uid: uid,
            reps: 2,
            modesEnabled: true,
            typingEnabled: false,
            audioExists: (_, _) => true,
          );
          if (p.mode == ReviewMode.cloze) clozeVocab++;
        }
      });
      // Với 50 từ mẫu phần lớn che được (danh từ, động từ, tính từ đã chia).
      expect(clozeVocab, greaterThanOrEqualTo(40), reason: 'số từ che được: $clozeVocab/50');
      await finish(tester);
    });
  });

  group('màn ôn', () {
    testWidgets(
      'cloze: hiện chỗ trống + nghĩa + gợi ý, giấu đáp án; lật thì tô đáp án; srs_cards chỉ đổi qua review()',
      (tester) async {
        await addCard(tester, 'n5s_v_0028', 'vocab', reps: 2);
        await pumpReview(tester);
        await pumpUntil(tester, find.byKey(const ValueKey('cloze_blank')));
        expect(find.byKey(const ValueKey('card_front')), findsOneWidget);
        expect(find.text('Điền khuyết'), findsOneWidget);
        expect(find.byKey(const ValueKey('cloze_translation')), findsOneWidget);
        expect(find.textContaining('Gợi ý:'), findsOneWidget);
        expect(find.byKey(const ValueKey('card_back')), findsNothing);
        expect(find.byKey(const ValueKey('cloze_answer')), findsNothing);
        final before = await cards(tester);

        await tapKey(tester, 'show_answer');
        expect(find.byKey(const ValueKey('cloze_answer')), findsOneWidget);
        expect(find.byKey(const ValueKey('cloze_blank')), findsNothing);
        expect(find.byKey(const ValueKey('card_back')), findsOneWidget);
        for (final k in ['rate_1', 'rate_2', 'rate_3', 'rate_4']) {
          expect(find.byKey(ValueKey(k)), findsOneWidget);
        }
        expect(await cards(tester), before, reason: 'lật thẻ không đổi srs_cards');

        await tapKey(tester, 'rate_3');
        final after = (await cards(tester)).single;
        expect(after.reps, 3, reason: 'chỉ ReviewService.review ghi srs_cards');
        expect(feedback.count('correct'), 1);
        await finish(tester);
      },
    );

    testWidgets('grammar cloze từ reps ≥ 1', (tester) async {
      await addCard(tester, 'n5s_g_0007', 'grammar', reps: 1);
      await pumpReview(tester);
      await pumpUntil(tester, find.byKey(const ValueKey('cloze_blank')));
      expect(find.text('Điền khuyết'), findsOneWidget);
      await tapKey(tester, 'show_answer');
      expect(find.byKey(const ValueKey('cloze_answer')), findsOneWidget);
      expect(find.byKey(const ValueKey('card_back')), findsOneWidget);
      await finish(tester);
    });

    testWidgets('tắt chế độ trong Cài đặt → lật thẻ như cũ', (tester) async {
      await addCard(tester, 'n5s_v_0028', 'vocab', reps: 2);
      await pumpReview(tester, settings: const AppSettingsData(reviewModesEnabled: false));
      await pumpUntil(tester, find.byKey(const ValueKey('card_front')));
      expect(find.byKey(const ValueKey('cloze_blank')), findsNothing);
      expect(find.text('食べる'), findsOneWidget);
      expect(find.text('Điền khuyết'), findsNothing);
      await finish(tester);
    });

    testWidgets('listen: ẩn chữ, tự phát audio khi hiện thẻ, có nút phát lại', (tester) async {
      await addCard(tester, 'n5s_v_0021', 'vocab', reps: 4);
      await pumpReview(tester);
      await pumpUntil(tester, find.byKey(const ValueKey('listen_replay')));
      await settle(tester);
      expect(find.text('Nghe'), findsOneWidget);
      expect(find.text('水'), findsNothing, reason: 'chế độ nghe ẩn chữ');
      expect(audio.played, hasLength(1));
      expect(audio.played.single, contains('n5s_v_0021.mp3'));

      await tapKey(tester, 'listen_replay');
      expect(audio.played, hasLength(2));

      await tapKey(tester, 'show_answer');
      expect(find.text('水'), findsWidgets, reason: 'mặt sau hiện từ');
      expect(find.text('みず'), findsWidgets);
      expect(find.byKey(const ValueKey('card_back')), findsOneWidget);
      await finish(tester);
    });

    testWidgets('listen luôn tự phát kể cả khi tắt tự phát audio của flashcard', (tester) async {
      await addCard(tester, 'n5s_v_0021', 'vocab', reps: 5);
      await pumpReview(tester, settings: const AppSettingsData(autoPlayAudio: false));
      await pumpUntil(tester, find.byKey(const ValueKey('listen_replay')));
      await settle(tester);
      expect(audio.played, hasLength(1));
      await finish(tester);
    });

    int typingReps(String uid) => (4 + stableHash(uid)).isEven ? 4 : 5; // (reps + hash) chẵn → typing

    Future<void> startTyping(WidgetTester tester) async {
      const uid = 'n5s_v_0021';
      await addCard(tester, uid, 'vocab', reps: typingReps(uid));
      await pumpReview(tester, settings: const AppSettingsData(typingModeEnabled: true));
      await pumpUntil(tester, find.byKey(const ValueKey('typing_input')));
    }

    testWidgets('typing sai: chỉ bật Quên + nút chấp nhận; bấm chấp nhận thì bật đủ 4 nút', (tester) async {
      await startTyping(tester);
      expect(find.text('Gõ kana'), findsOneWidget);
      expect(find.byKey(const ValueKey('show_answer')), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('typing_input')), 'abc');
      await tester.pump();
      await tapKey(tester, 'typing_check');
      expect(find.byKey(const ValueKey('typing_wrong')), findsOneWidget);
      expect(find.text('Đáp án: みず'), findsOneWidget);
      expect(feedback.calls, ['wrong']);
      expect(enabled(tester, 'rate_1'), isTrue);
      for (final k in ['rate_2', 'rate_3', 'rate_4']) {
        expect(enabled(tester, k), isFalse, reason: k);
      }
      expect(find.byKey(const ValueKey('typing_accept')), findsOneWidget);

      await tapKey(tester, 'typing_accept');
      for (final k in ['rate_1', 'rate_2', 'rate_3', 'rate_4']) {
        expect(enabled(tester, k), isTrue, reason: k);
      }
      expect(find.byKey(const ValueKey('typing_accept')), findsNothing);
      expect(feedback.calls, ['wrong', 'correct']);
      await finish(tester);
    });

    testWidgets('typing sai rồi chấm Quên: ghi lịch qua review(), không phát âm thanh lặp', (tester) async {
      await startTyping(tester);
      await tester.enterText(find.byKey(const ValueKey('typing_input')), 'tabeta');
      await tester.pump();
      await tapKey(tester, 'typing_check');
      await tapKey(tester, 'rate_1');
      final after = (await cards(tester)).single;
      expect(after.lapses, 1);
      expect(feedback.count('wrong'), 1, reason: 'đã phát lúc kiểm tra, không phát lại khi chấm');
      await finish(tester);
    });

    testWidgets('typing đúng bằng romaji: hiển thị hiragana, mở đủ 4 nút, không có nút chấp nhận', (tester) async {
      await startTyping(tester);
      await tester.enterText(find.byKey(const ValueKey('typing_input')), 'mizu');
      await tester.pump();
      expect(find.text('みず'), findsOneWidget, reason: 'romaji đổi ngay sang hiragana trong ô nhập');
      await tapKey(tester, 'typing_check');
      expect(find.byKey(const ValueKey('typing_correct')), findsOneWidget);
      expect(feedback.calls, ['correct']);
      for (final k in ['rate_1', 'rate_2', 'rate_3', 'rate_4']) {
        expect(enabled(tester, k), isTrue, reason: k);
      }
      expect(find.byKey(const ValueKey('typing_accept')), findsNothing);
      await finish(tester);
    });

    testWidgets('typing: ô rỗng thì nút Kiểm tra bị khoá', (tester) async {
      await startTyping(tester);
      expect(enabled(tester, 'typing_check'), isFalse);
      await finish(tester);
    });

    testWidgets('Kanji: gợi ý 2 lớp trước khi lật, không chặn chấm điểm', (tester) async {
      await addCard(tester, 'n5s_k_0001', 'kanji');
      await pumpReview(tester);
      await pumpUntil(tester, find.byKey(const ValueKey('kanji_hint')));
      expect(find.byKey(const ValueKey('hint_1')), findsNothing);
      expect(find.text('Gợi ý'), findsOneWidget);

      await tapKey(tester, 'kanji_hint');
      expect(find.byKey(const ValueKey('hint_1')), findsOneWidget);
      expect(find.textContaining('Hán Việt: NHẬT'), findsOneWidget);
      expect(find.textContaining('Bộ thủ'), findsOneWidget);
      expect(find.byKey(const ValueKey('hint_2')), findsNothing);
      expect(find.text('Gợi ý thêm'), findsOneWidget);

      await tapKey(tester, 'kanji_hint');
      expect(find.byKey(const ValueKey('hint_2')), findsOneWidget);
      expect(find.text('Hình mặt trời có một chấm ở giữa.'), findsOneWidget);
      expect(find.byKey(const ValueKey('kanji_hint')), findsNothing, reason: 'hết lớp gợi ý');

      await tapKey(tester, 'show_answer');
      expect(find.byKey(const ValueKey('hint_used')), findsOneWidget);
      expect(find.byKey(const ValueKey('card_back')), findsOneWidget);
      await tapKey(tester, 'rate_3');
      expect((await cards(tester)).single.reps, 1);
      await finish(tester);
    });

    testWidgets('Kanji chưa dùng gợi ý: không có nhãn "Đã gợi ý"', (tester) async {
      await addCard(tester, 'n5s_k_0001', 'kanji');
      await pumpReview(tester);
      await tapKey(tester, 'show_answer');
      expect(find.byKey(const ValueKey('hint_used')), findsNothing);
      await finish(tester);
    });

    testWidgets('Cram vẫn chạy với chế độ mới và không đổi srs_cards', (tester) async {
      await addCard(tester, 'n5s_v_0028', 'vocab', reps: 2);
      final before = await cards(tester);
      await pumpReview(tester, cram: true);
      await pumpUntil(tester, find.byKey(const ValueKey('cloze_blank')));
      await tapKey(tester, 'show_answer');
      expect(find.byKey(const ValueKey('rate_2')), findsNothing, reason: 'Cram chỉ có 2 nút');
      await tapKey(tester, 'rate_3');
      expect(await cards(tester), before);
      final logs = await db(tester, () => env.progress.select(env.progress.reviewLogs).get());
      expect(logs.single.isCram, isTrue);
      await finish(tester);
    });
  });

  group('cài đặt chế độ ôn', () {
    test('mặc định: bật xoay chế độ, tắt gõ kana; lưu và đọc lại được', () async {
      final repo = SettingsRepository(env.progress);
      var s = await repo.load();
      expect((s.reviewModesEnabled, s.typingModeEnabled), (true, false));
      await repo.setReviewModesEnabled(false);
      await repo.setTypingModeEnabled(true);
      s = await repo.load();
      expect((s.reviewModesEnabled, s.typingModeEnabled), (false, true));
      expect(await env.progress.getSetting('review_modes_enabled'), '0');
      expect(await env.progress.getSetting('typing_mode_enabled'), '1');
    });
  });
}
