import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/domain/models/quiz_models.dart';
import 'package:kids_video_english/features/game_quiz/result_args.dart';

import 'feature_test_helpers.dart';
import 'games/game_test_helpers.dart';

ResultArgs _args(int stars, {String? sticker = 'images/stickers/s1.png'}) =>
    ResultArgs(
      result: QuizResult(stars: stars, firstTryCount: stars * 2, total: 6),
      newSticker: sticker,
    );

Future<QuizHarness> _open(
  WidgetTester tester, {
  ResultArgs? args,
  String path = '/topic/t_quiz/result',
  Size size = const Size(360, 640),
  Brightness brightness = Brightness.light,
}) async {
  final h = await pumpQuizApp(tester, size: size, brightness: brightness);
  h.router.go(path, extra: args);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return h;
}

void main() {
  for (final stars in [1, 2, 3]) {
    testWidgets('hiển thị đúng $stars sao + sticker mới + Momo + celebrate', (
      tester,
    ) async {
      final h = await _open(tester, args: _args(stars));
      for (var i = 0; i < 3; i++) {
        expect(
          find.byKey(ValueKey('star_lit_$i')),
          i < stars ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(ValueKey('star_off_$i')),
          i < stars ? findsNothing : findsOneWidget,
        );
      }
      expect(find.byKey(const Key('result_sticker')), findsOneWidget);
      expect(find.text('Sticker mới!'), findsOneWidget);
      expect(find.byKey(const Key('result_momo')), findsOneWidget);
      expect(find.text('Đúng ngay ${stars * 2}/6 câu'), findsOneWidget);
      expect(h.audio.count('celebrate'), 1);
      await disposeTree(tester);
    });
  }

  testWidgets('hết sticker → câu khen "Con đã có đủ sticker rồi!"', (
    tester,
  ) async {
    await _open(tester, args: _args(3, sticker: null));
    expect(find.text('Con đã có đủ sticker rồi!'), findsOneWidget);
    expect(find.byKey(const Key('result_sticker')), findsNothing);
    await disposeTree(tester);
  });

  testWidgets(
    'lưu tiến độ thất bại → thông báo nhẹ nhàng, không báo đủ sticker',
    (tester) async {
      await _open(
        tester,
        args: const ResultArgs(
          result: QuizResult(stars: 2, firstTryCount: 4, total: 6),
          saveFailed: true,
        ),
      );
      expect(find.textContaining('chưa lưu được'), findsOneWidget);
      expect(find.text('Con đã có đủ sticker rồi!'), findsNothing);
      await disposeTree(tester);
    },
  );

  testWidgets('Chơi lại giữ nguyên game; về chủ đề quay hub', (tester) async {
    final h = await _open(
      tester,
      args: _args(2),
      path: '/topic/t_quiz/result?game=balloonPop',
    );
    await tester.tap(find.byKey(const Key('result_replay')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(currentUri(h.router), '/topic/t_quiz/play?game=balloonPop');
    expect(find.byKey(const Key('session_progress')), findsOneWidget);
    await disposeTree(tester);
  });

  testWidgets('Về chủ đề → /topic/<id>', (tester) async {
    final h = await _open(tester, args: _args(3));
    await tester.tap(find.byKey(const Key('result_back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(currentUri(h.router), '/topic/t_quiz');
    await disposeTree(tester);
  });

  testWidgets('Chơi lại không có game → chơi trộn', (tester) async {
    final h = await _open(tester, args: _args(3));
    await tester.tap(find.byKey(const Key('result_replay')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(currentUri(h.router), '/topic/t_quiz/play');
    await disposeTree(tester);
  });

  testWidgets('extra null → màn thân thiện + nút điều hướng, không celebrate', (
    tester,
  ) async {
    final h = await _open(tester);
    expect(find.text('Chưa có kết quả nào'), findsOneWidget);
    expect(find.byKey(const ValueKey('star_lit_0')), findsNothing);
    expect(h.audio.count('celebrate'), 0);
    await tester.tap(find.byKey(const Key('result_back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(currentUri(h.router), '/topic/t_quiz');
    await disposeTree(tester);
  });

  group('không overflow', () {
    for (final size in const [Size(360, 640), Size(640, 360)]) {
      for (final brightness in Brightness.values) {
        for (final withSticker in [true, false]) {
          testWidgets(
            '${size.width.toInt()}x${size.height.toInt()} ${brightness.name} '
            'sticker=$withSticker',
            (tester) async {
              await _open(
                tester,
                args: _args(
                  3,
                  sticker: withSticker ? 'images/stickers/s1.png' : null,
                ),
                size: size,
                brightness: brightness,
              );
              await tester.pump(const Duration(seconds: 3));
              expect(tester.takeException(), isNull);
              await disposeTree(tester);
            },
          );
        }
      }
    }
  });
}
