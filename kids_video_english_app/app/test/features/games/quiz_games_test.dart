import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/data/media_resolver.dart';
import 'package:kids_video_english/domain/models/quiz_models.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';
import 'package:kids_video_english/features/game_quiz/games/balloon_pop_game.dart';
import 'package:kids_video_english/features/game_quiz/games/feed_momo_game.dart';
import 'package:kids_video_english/features/game_quiz/games/memory_match_game.dart';
import 'package:kids_video_english/features/game_quiz/games/tap_find_game.dart';

import 'game_test_helpers.dart';

typedef GameBuilder = Widget Function(
  QuizRound round,
  FakeAudioService audio,
  ValueChanged<RoundOutcome> onDone,
);

final _topic = quizTopic();
const _resolver = MediaResolver();

QuizRound _pickRound(GameType type) => QuizRound.pick(
  type: type,
  target: _topic.words[0],
  choices: [_topic.words[1], _topic.words[0], _topic.words[2]],
);

final _builders = <GameType, GameBuilder>{
  GameType.tapFind: (r, a, d) => TapFindGame(
    round: r,
    topic: _topic,
    resolver: _resolver,
    audio: a,
    onDone: d,
  ),
  GameType.balloonPop: (r, a, d) => BalloonPopGame(
    round: r,
    topic: _topic,
    resolver: _resolver,
    audio: a,
    onDone: d,
  ),
  GameType.feedMomo: (r, a, d) => FeedMomoGame(
    round: r,
    topic: _topic,
    resolver: _resolver,
    audio: a,
    onDone: d,
  ),
};

void main() {
  for (final entry in _builders.entries) {
    final type = entry.key;
    group(type.name, () {
      late FakeAudioService audio;
      late List<RoundOutcome> done;

      Future<void> pumpIt(WidgetTester tester, {Size? size}) async {
        audio = FakeAudioService();
        done = [];
        await pumpGameWidget(
          tester,
          entry.value(_pickRound(type), audio, done.add),
          size: size ?? const Size(360, 640),
        );
      }

      testWidgets('đọc đề đầu vòng: instruction rồi từ đích', (tester) async {
        await pumpIt(tester);
        expect(audio.calls, contains('speak:w0'));
        if (type != GameType.feedMomo) {
          expect(audio.calls.first, 'instruction:where_is');
          expect(audio.calls.indexOf('speak:w0'), 1);
        }
        expect(find.byKey(const Key('game_prompt')), findsOneWidget);
        await disposeTree(tester);
      });

      testWidgets('3 lựa chọn, vùng chạm >= 64dp', (tester) async {
        await pumpIt(tester);
        for (final id in ['w0', 'w1', 'w2']) {
          final size = tester.getSize(choice(id));
          expect(size.width, greaterThanOrEqualTo(64));
          expect(size.height, greaterThanOrEqualTo(64));
        }
        await disposeTree(tester);
      });

      testWidgets('chọn đúng ngay lần đầu → firstTry true sau hiệu ứng', (
        tester,
      ) async {
        await pumpIt(tester);
        await tester.tap(choice('w0'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(done, isEmpty);
        expect(audio.count('praise'), 1);
        expect(audio.count('tryAgain'), 0);
        await tester.pump(afterCorrect);
        expect(done, hasLength(1));
        expect(done.single.firstTry, isTrue);
        if (type == GameType.balloonPop) {
          expect(audio.count('sfx:tap_pop'), 1);
        }
        await disposeTree(tester);
      });

      testWidgets('chọn sai 1 lần rồi đúng → firstTry false, chưa có glow', (
        tester,
      ) async {
        await pumpIt(tester);
        await tester.tap(choice('w1'));
        await tester.pump(afterWrong);
        expect(audio.count('tryAgain'), 1);
        expect(glow('w0'), findsNothing);
        await tester.tap(choice('w0'));
        await tester.pump(afterCorrect);
        expect(done.single.firstTry, isFalse);
        expect(audio.count('praise'), 1);
        await disposeTree(tester);
      });

      testWidgets('sai 2 lần → glow đáp án đúng', (tester) async {
        await pumpIt(tester);
        await tester.tap(choice('w1'));
        await tester.pump(afterWrong);
        await tester.tap(choice('w2'));
        await tester.pump(afterWrong);
        expect(glow('w0'), findsOneWidget);
        expect(glow('w1'), findsNothing);
        expect(done, isEmpty);
        await tester.tap(choice('w0'));
        await tester.pump(afterCorrect);
        expect(done.single.firstTry, isFalse);
        await disposeTree(tester);
      });

      testWidgets('khóa chạm: chạm đúp / chạm trong lúc hiệu ứng chỉ tính 1', (
        tester,
      ) async {
        await pumpIt(tester);
        await tester.tap(choice('w0'));
        await tester.pump(const Duration(milliseconds: 100));
        // Bóng đúng đã nổ (biến mất) nên chỉ chạm lại khi thẻ còn đó.
        if (choice('w0').evaluate().isNotEmpty) {
          await tester.tap(choice('w0'), warnIfMissed: false);
        }
        await tester.tap(choice('w1'), warnIfMissed: false);
        await tester.pump(afterCorrect);
        await tester.pump(afterCorrect);
        expect(done, hasLength(1));
        expect(audio.count('praise'), 1);
        expect(audio.count('tryAgain'), 0);
        await disposeTree(tester);
      });

      testWidgets('chạm sai 2 lần liên tiếp quá nhanh chỉ tính 1 lần sai', (
        tester,
      ) async {
        await pumpIt(tester);
        await tester.tap(choice('w1'));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(choice('w2'), warnIfMissed: false);
        await tester.pump(afterWrong);
        expect(audio.count('tryAgain'), 1);
        expect(glow('w0'), findsNothing);
        await disposeTree(tester);
      });

      testWidgets('không overflow ở 640x360', (tester) async {
        await pumpIt(tester, size: const Size(640, 360));
        expect(tester.takeException(), isNull);
        for (final id in ['w0', 'w1', 'w2']) {
          expect(tester.getSize(choice(id)).width, greaterThanOrEqualTo(64));
        }
        await disposeTree(tester);
      });

      testWidgets('dispose giữa chừng không để Timer treo', (tester) async {
        await pumpIt(tester);
        await tester.tap(choice('w0'));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(afterCorrect);
        expect(done, isEmpty);
      });
    });
  }

  group('feedMomo kéo thả', () {
    late FakeAudioService audio;
    late List<RoundOutcome> done;

    Future<void> pumpIt(WidgetTester tester) async {
      audio = FakeAudioService();
      done = [];
      await pumpGameWidget(
        tester,
        _builders[GameType.feedMomo]!(
          _pickRound(GameType.feedMomo),
          audio,
          done.add,
        ),
      );
    }

    Future<void> dragToMomo(WidgetTester tester, String id) async {
      final from = tester.getCenter(choice(id));
      final to = tester.getCenter(find.byKey(const Key('momo_target')));
      await tester.dragFrom(from, to - from);
      await tester.pump();
    }

    testWidgets('kéo đúng món vào Momo → firstTry true, Momo vui', (
      tester,
    ) async {
      await pumpIt(tester);
      expect(find.byKey(const Key('momo_idle')), findsOneWidget);
      await dragToMomo(tester, 'w0');
      expect(find.byKey(const Key('momo_cheer')), findsOneWidget);
      await tester.pump(afterCorrect);
      expect(done.single.firstTry, isTrue);
      await disposeTree(tester);
    });

    testWidgets('kéo sai món rồi đúng → firstTry false', (tester) async {
      await pumpIt(tester);
      await dragToMomo(tester, 'w1');
      expect(audio.count('tryAgain'), 1);
      expect(done, isEmpty);
      await tester.pump(afterWrong);
      await dragToMomo(tester, 'w0');
      await tester.pump(afterCorrect);
      expect(done.single.firstTry, isFalse);
      await disposeTree(tester);
    });

    testWidgets('thả ra ngoài Momo không tính là chọn', (tester) async {
      await pumpIt(tester);
      final from = tester.getCenter(choice('w0'));
      await tester.dragFrom(from, const Offset(40, 0));
      await tester.pump(afterCorrect);
      expect(done, isEmpty);
      expect(audio.count('praise'), 0);
      await disposeTree(tester);
    });
  });

  group('memoryMatch', () {
    late FakeAudioService audio;
    late List<RoundOutcome> done;
    final pairs = _topic.words.take(3).toList();

    Future<void> pumpIt(WidgetTester tester, {Size? size}) async {
      audio = FakeAudioService();
      done = [];
      await pumpGameWidget(
        tester,
        MemoryMatchGame(
          round: QuizRound.memory(pairs: pairs),
          topic: _topic,
          resolver: _resolver,
          audio: audio,
          onDone: done.add,
        ),
        size: size ?? const Size(360, 640),
      );
    }

    Finder card(String wordId, int copy) =>
        find.byKey(ValueKey('memory_card_${wordId}_$copy'));

    Future<void> match(WidgetTester tester, String wordId) async {
      await tester.tap(card(wordId, 0));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(card(wordId, 1));
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> mismatch(WidgetTester tester, String a, String b) async {
      await tester.tap(card(a, 0));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(card(b, 0));
      await tester.pump(const Duration(milliseconds: 1000));
    }

    testWidgets('6 thẻ, đọc memory_intro, vùng chạm >= 64', (tester) async {
      await pumpIt(tester);
      expect(audio.calls.first, 'instruction:memory_intro');
      var n = 0;
      for (final w in pairs) {
        for (final c in [0, 1]) {
          n++;
          expect(tester.getSize(card(w.id, c)).width, greaterThanOrEqualTo(64));
        }
      }
      expect(n, 6);
    });

    testWidgets('0 lần sai → firstTry true, lật thẻ đọc từ', (tester) async {
      await pumpIt(tester);
      for (final w in pairs) {
        await match(tester, w.id);
      }
      expect(audio.count('speak:w0'), 2);
      expect(done, isEmpty);
      await tester.pump(afterCorrect);
      expect(done.single.firstTry, isTrue);
      expect(audio.count('praise'), 1);
    });

    testWidgets('2 lần sai vẫn firstTry (biên Q7)', (tester) async {
      await pumpIt(tester);
      await mismatch(tester, 'w0', 'w1');
      await mismatch(tester, 'w1', 'w2');
      for (final w in pairs) {
        await match(tester, w.id);
      }
      await tester.pump(afterCorrect);
      expect(done.single.firstTry, isTrue);
    });

    testWidgets('3 lần sai → firstTry false và có glow gợi ý', (tester) async {
      await pumpIt(tester);
      await mismatch(tester, 'w0', 'w1');
      expect(audio.count('tryAgain'), 1);
      await mismatch(tester, 'w1', 'w2');
      expect(find.byKey(const ValueKey('glow_w1_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('glow_w1_1')), findsOneWidget);
      await mismatch(tester, 'w2', 'w0');
      for (final w in pairs) {
        await match(tester, w.id);
      }
      await tester.pump(afterCorrect);
      expect(done.single.firstTry, isFalse);
    });

    testWidgets('chạm thẻ khi đang úp lại sai bị khóa', (tester) async {
      await pumpIt(tester);
      await tester.tap(card('w0', 0));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(card('w1', 0));
      await tester.pump(const Duration(milliseconds: 50));
      final before = audio.count('speak:w2');
      await tester.tap(card('w2', 0));
      await tester.pump(const Duration(milliseconds: 50));
      expect(audio.count('speak:w2'), before);
      await tester.pump(const Duration(milliseconds: 1000));
    });

    testWidgets('không overflow ở 640x360', (tester) async {
      await pumpIt(tester, size: const Size(640, 360));
      expect(tester.takeException(), isNull);
    });

    testWidgets('dispose giữa lúc úp thẻ không lỗi', (tester) async {
      await pumpIt(tester);
      await tester.tap(card('w0', 0));
      await tester.tap(card('w1', 0));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      expect(done, isEmpty);
    });
  });

  test('FakeAudioService ghi nhận speakWord cho từ có audio', () async {
    final audio = FakeAudioService();
    await audio.speakWord(
      _topic.words[0],
      const AssetMedia('assets/audio/words/x.mp3'),
    );
    expect(audio.calls, ['speak:w0']);
  });
}
