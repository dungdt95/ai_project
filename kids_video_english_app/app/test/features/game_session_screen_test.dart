import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/domain/logic/quiz_generator.dart';
import 'package:kids_video_english/domain/models/quiz_models.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';

import 'feature_test_helpers.dart';
import 'games/game_test_helpers.dart';

const _seed = 7;

List<QuizRound> _expectedRounds(VideoTopic topic, QuizMode mode) =>
    QuizGenerator(random: Random(_seed)).generate(topic.words, mode: mode);

/// Giải đúng một vòng bằng cách chạm các key ổn định trên thẻ.
Future<void> _solve(WidgetTester tester, QuizRound round) async {
  if (round.type == GameType.memoryMatch) {
    for (final w in round.pairs) {
      for (final c in [0, 1]) {
        await tester.tap(find.byKey(ValueKey('memory_card_${w.id}_$c')));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
  } else {
    final target = round.target;
    expect(target, isNotNull);
    await tester.tap(choice(target?.id ?? ''));
  }
  await tester.pump(afterCorrect);
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  final topic = quizTopic();

  testWidgets('chơi hết 6 vòng: lưu 3 sao + sticker đầu, sang màn kết quả', (
    tester,
  ) async {
    final h = await pumpQuizApp(
      tester,
      location: '/topic/t_quiz/play',
      seed: _seed,
    );
    final rounds = _expectedRounds(topic, const QuizMode.mixed());
    expect(rounds, hasLength(6));
    expect(find.byKey(const Key('session_progress')), findsOneWidget);

    for (var i = 0; i < rounds.length; i++) {
      expect(currentUri(h.router), '/topic/t_quiz/play');
      await _solve(tester, rounds[i]);
    }
    await tester.pump(const Duration(milliseconds: 500));

    expect(currentUri(h.router), '/topic/t_quiz/result');
    final saved = await h.storage.get('t_quiz');
    expect(saved.bestStars, 3);
    expect(saved.unlockedStickers, ['images/stickers/s1.png']);
    expect(find.byKey(const ValueKey('star_lit_2')), findsOneWidget);
    expect(find.byKey(const Key('result_sticker')), findsOneWidget);
    expect(h.audio.count('praise'), greaterThanOrEqualTo(6));
    await disposeTree(tester);
  });

  testWidgets('chơi lần 2 mở sticker kế tiếp, bestStars không tụt', (
    tester,
  ) async {
    final h = await pumpQuizApp(
      tester,
      location: '/topic/t_quiz/play?game=tapFind',
      seed: _seed,
    );
    await h.storage.recordSession('t_quiz', 3, topic.stickers);
    final rounds = _expectedRounds(
      topic,
      const QuizMode.single(GameType.tapFind),
    );
    // Sai 1 lần ở mọi vòng → 1 sao, nhưng bestStars cũ (3) được giữ.
    for (final r in rounds) {
      final wrong = r.choices.firstWhere((w) => w.id != r.target?.id);
      await tester.tap(choice(wrong.id));
      await tester.pump(afterWrong);
      await tester.tap(choice(r.target?.id ?? ''));
      await tester.pump(afterCorrect);
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.pump(const Duration(milliseconds: 500));
    final saved = await h.storage.get('t_quiz');
    expect(saved.bestStars, 3);
    expect(saved.unlockedStickers, [
      'images/stickers/s1.png',
      'images/stickers/s2.png',
    ]);
    expect(currentUri(h.router), '/topic/t_quiz/result?game=tapFind');
    expect(find.byKey(const ValueKey('star_lit_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('star_lit_1')), findsNothing);
    await disposeTree(tester);
  });

  testWidgets('game=memoryMatch chỉ ra các vòng lật thẻ', (tester) async {
    await pumpQuizApp(
      tester,
      location: '/topic/t_quiz/play?game=memoryMatch',
      seed: _seed,
    );
    expect(find.byKey(const Key('game_prompt')), findsOneWidget);
    expect(find.text('Find the pairs!'), findsOneWidget);
    final first = _expectedRounds(
      topic,
      const QuizMode.single(GameType.memoryMatch),
    ).first;
    for (final w in first.pairs) {
      expect(find.byKey(ValueKey('memory_card_${w.id}_0')), findsOneWidget);
    }
    await disposeTree(tester);
  });

  testWidgets('game không hợp lệ → quay về chế độ trộn', (tester) async {
    await pumpQuizApp(
      tester,
      location: '/topic/t_quiz/play?game=abc',
      seed: _seed,
    );
    final first = _expectedRounds(topic, const QuizMode.mixed()).first;
    final key = first.type == GameType.memoryMatch
        ? ValueKey('memory_card_${first.pairs.first.id}_0')
        : ValueKey('choice_${first.target?.id}');
    expect(find.byKey(key), findsOneWidget);
    await disposeTree(tester);
  });

  testWidgets('nút loa đọc lại từ đích bằng speakWord', (tester) async {
    final h = await pumpQuizApp(
      tester,
      location: '/topic/t_quiz/play?game=tapFind',
      seed: _seed,
    );
    final target = _expectedRounds(
      topic,
      const QuizMode.single(GameType.tapFind),
    ).first.target;
    final before = h.audio.count('speak:${target?.id}');
    await tester.tap(find.byKey(const Key('session_speaker')));
    await tester.pump();
    expect(h.audio.count('speak:${target?.id}'), before + 1);
    await disposeTree(tester);
  });

  testWidgets('nút loa ở vòng lật thẻ phát lại hướng dẫn', (tester) async {
    final h = await pumpQuizApp(
      tester,
      location: '/topic/t_quiz/play?game=memoryMatch',
      seed: _seed,
    );
    final before = h.audio.count('instruction:memory_intro');
    await tester.tap(find.byKey(const Key('session_speaker')));
    await tester.pump();
    expect(h.audio.count('instruction:memory_intro'), before + 1);
    await disposeTree(tester);
  });

  testWidgets('nút Thoát: hỏi xác nhận, ở lại hoặc thoát', (tester) async {
    final h = await pumpQuizApp(tester, seed: _seed);
    h.router.push('/topic/t_quiz/play?game=tapFind');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byKey(const Key('session_exit')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('exit_dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('exit_stay')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('exit_dialog')), findsNothing);
    expect(currentUri(h.router), '/topic/t_quiz/play?game=tapFind');

    await tester.tap(find.byKey(const Key('session_exit')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('exit_leave')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(currentUri(h.router), '/');
    expect(h.audio.count('stop'), 1);
    await disposeTree(tester);
  });

  testWidgets('chủ đề không tồn tại → màn lỗi thân thiện', (tester) async {
    await pumpQuizApp(tester, location: '/topic/nope/play');
    expect(find.text('Không tìm thấy chủ đề'), findsOneWidget);
    expect(find.byKey(const Key('session_error_back')), findsOneWidget);
  });

  testWidgets('chủ đề ít hơn 3 từ → màn lỗi thân thiện', (tester) async {
    await pumpQuizApp(
      tester,
      location: '/topic/t_quiz/play',
      topics: [quizTopic(words: 2)],
    );
    expect(find.text('Chủ đề này chưa đủ từ'), findsOneWidget);
  });

  testWidgets('thanh tiến độ tăng sau mỗi vòng', (tester) async {
    final h = await pumpQuizApp(
      tester,
      location: '/topic/t_quiz/play',
      seed: _seed,
    );
    final rounds = _expectedRounds(topic, const QuizMode.mixed());
    int lit() => find.byIcon(Icons.star_rounded).evaluate().length;
    expect(lit(), 0);
    await _solve(tester, rounds[0]);
    expect(lit(), 1);
    await _solve(tester, rounds[1]);
    expect(lit(), 2);
    expect(h.audio.count('praise'), greaterThanOrEqualTo(2));
    await disposeTree(tester);
  });

  group('không overflow', () {
    const sizes = [Size(360, 640), Size(640, 360)];
    for (final size in sizes) {
      for (final brightness in Brightness.values) {
        for (final type in GameType.values) {
          testWidgets(
            '${type.name} ${size.width.toInt()}x${size.height.toInt()} '
            '${brightness.name}',
            (tester) async {
              await pumpQuizApp(
                tester,
                location: '/topic/t_quiz/play?game=${type.name}',
                size: size,
                brightness: brightness,
                seed: _seed,
              );
              await tester.pump(const Duration(seconds: 2));
              expect(tester.takeException(), isNull);
              await disposeTree(tester);
            },
          );
        }
      }
    }
  });
}
