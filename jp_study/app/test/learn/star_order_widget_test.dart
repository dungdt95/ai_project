import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/features/exercises/exercise_widgets.dart';

import '../support/pack_fixtures.dart';
import 'exercise_controllers_test.dart' show starQ;
import 'learn_test_support.dart';

void main() {
  late TestEnv env;

  setUp(() => env = TestEnv.create());
  tearDown(() async => env.dispose());

  Future<List<bool>> pumpStar(WidgetTester tester) async {
    final answers = <bool>[];
    await tester.pumpWidget(
      providerScope(
        appEnvFor(env),
        FakeAudioService(),
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StarOrderExercise(question: starQ(), onAnswered: answers.add),
            ),
          ),
        ),
      ),
    );
    return answers;
  }

  Finder piece(int i) => find.byKey(ValueKey('piece_$i'));
  Finder slot(int i) => find.byKey(ValueKey('slot_$i'));
  Finder check() => find.byKey(const ValueKey('check_button'));

  testWidgets('star_order: ô ★ được đánh dấu, nút Kiểm tra bị khoá tới khi đủ 4 ô', (tester) async {
    await pumpStar(tester);
    expect(find.byKey(const ValueKey('star_2')), findsOneWidget);
    expect(find.text('★'), findsOneWidget);
    expect(tester.widget<FilledButton>(check()).onPressed, isNull);
    for (final i in [3, 0, 2]) {
      await tester.tap(piece(i));
      await tester.pump();
    }
    expect(tester.widget<FilledButton>(check()).onPressed, isNull);
    await tester.tap(piece(1));
    await tester.pump();
    expect(tester.widget<FilledButton>(check()).onPressed, isNotNull);
  });

  testWidgets('star_order: chạm mảnh đặt vào ô kế tiếp, chạm ô để gỡ', (tester) async {
    await pumpStar(tester);
    await tester.tap(piece(3)); // パン
    await tester.pump();
    expect(find.descendant(of: slot(0), matching: find.text('パン')), findsOneWidget);

    await tester.tap(piece(0)); // を
    await tester.pump();
    expect(find.descendant(of: slot(1), matching: find.text('を')), findsOneWidget);

    await tester.tap(slot(0)); // gỡ パン
    await tester.pump();
    expect(find.descendant(of: slot(0), matching: find.text('パン')), findsNothing);

    await tester.tap(piece(2)); // 食べ vào ô trống đầu tiên = ô 0
    await tester.pump();
    expect(find.descendant(of: slot(0), matching: find.text('食べ')), findsOneWidget);
  });

  testWidgets('star_order: đúng -> hiện câu hoàn chỉnh + giải thích, khoá thao tác', (tester) async {
    final answers = await pumpStar(tester);
    for (final i in [3, 0, 2, 1]) {
      await tester.tap(piece(i));
      await tester.pump();
    }
    await tester.tap(check());
    await tester.pump();
    expect(answers, [true]);
    expect(find.byKey(const ValueKey('result_correct')), findsOneWidget);
    expect(find.text('ここでパンを食べませんか。'), findsOneWidget);
    expect(find.text('gt'), findsOneWidget);
    expect(check(), findsNothing);
    // Sau khi chấm, chạm ô không gỡ được nữa.
    await tester.tap(slot(0));
    await tester.pump();
    expect(find.descendant(of: slot(0), matching: find.text('パン')), findsOneWidget);
  });

  testWidgets('star_order: mảnh ở ô ★ sai -> báo sai, vẫn hiện câu đúng', (tester) async {
    final answers = await pumpStar(tester);
    for (final i in [3, 0, 1, 2]) {
      await tester.tap(piece(i));
      await tester.pump();
    }
    await tester.tap(check());
    await tester.pump();
    expect(answers, [false]);
    expect(find.byKey(const ValueKey('result_wrong')), findsOneWidget);
    expect(find.text('ここでパンを食べませんか。'), findsOneWidget);
  });
}
