import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/app/m6_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/core/widgets/ruby_text.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/mistakes/mistake_repository.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';
import 'package:jpstudy/features/learn/grammar/grammar_detail_screen.dart';

import '../support/fake_feedback.dart';
import '../support/legacy_pack.dart';
import '../support/pack_fixtures.dart';
import 'learn_test_support.dart';

void main() {
  late TestEnv env;

  setUp(() => env = TestEnv.create());
  tearDown(() async => env.dispose());

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  MistakeRepository mistakes() => MistakeRepository(
    progress: env.progress,
    clock: env.clock,
    content: ContentRepository(env.content),
    srs: SrsRepository(progress: env.progress, clock: env.clock),
  );

  group('RubyText.highlight', () {
    Future<void> pumpRuby(
      WidgetTester tester,
      String text, {
      TextRange? highlight,
      bool furigana = true,
      ThemeData? theme,
    }) async {
      await tester.pumpWidget(
        providerScope(
          appEnvFor(env, settings: AppSettingsData(showFurigana: furigana)),
          FakeAudioService(),
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Center(child: RubyText(text, highlight: highlight)),
            ),
          ),
        ),
      );
    }

    Finder marks(Color bg) => find.byWidgetPredicate(
      (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == bg,
    );

    ColorScheme scheme(WidgetTester tester) => Theme.of(tester.element(find.byType(RubyText))).colorScheme;

    testWidgets('không truyền highlight: hiển thị y như cũ (không có nền tô)', (tester) async {
      await pumpRuby(tester, '{飲|の}みませんか。');
      expect(marks(scheme(tester).primaryContainer), findsNothing);
      expect(find.text('の'), findsOneWidget);
    });

    testWidgets('không truyền highlight, tắt furigana: chỉ còn chuỗi bỏ ruby như cũ', (tester) async {
      await pumpRuby(tester, '{飲|の}みませんか。', furigana: false);
      expect(find.text('飲みませんか。'), findsOneWidget);
    });

    testWidgets('highlight rỗng / ngoài phạm vi: không tô', (tester) async {
      await pumpRuby(tester, '{飲|の}みませんか。', highlight: const TextRange(start: 2, end: 2));
      expect(marks(scheme(tester).primaryContainer), findsNothing);
      await pumpRuby(tester, '{飲|の}みませんか。', highlight: const TextRange(start: 50, end: 60));
      expect(marks(scheme(tester).primaryContainer), findsNothing);
    });

    testWidgets('có furigana: chỉ các ký tự trong khoảng được tô, ruby vẫn nguyên', (tester) async {
      await pumpRuby(tester, '{飲|の}みませんか。', highlight: const TextRange(start: 2, end: 6));
      expect(marks(scheme(tester).primaryContainer), findsNWidgets(4)); // ま・せ・ん・か
      expect(find.text('の'), findsOneWidget);
      expect(find.text('飲'), findsOneWidget);
    });

    testWidgets('khoảng cắt ngang khối ruby: tô cả khối (cả furigana lẫn chữ gốc)', (tester) async {
      // plain = 私は学生です。 ; khoảng 3..4 chỉ chạm chữ 生 trong {学生|がくせい} (2..4).
      await pumpRuby(tester, '{私|わたし}は{学生|がくせい}です。', highlight: const TextRange(start: 3, end: 4));
      final bg = scheme(tester).primaryContainer;
      expect(marks(bg), findsOneWidget);
      final block = find.descendant(of: marks(bg), matching: find.byType(Text));
      expect(block, findsNWidgets(2));
      expect(find.descendant(of: marks(bg), matching: find.text('がくせい')), findsOneWidget);
      expect(find.descendant(of: marks(bg), matching: find.text('学生')), findsOneWidget);
    });

    testWidgets('tắt furigana: tô bằng nền + chữ đậm, chạy được ở dark mode', (tester) async {
      await pumpRuby(
        tester,
        '{飲|の}みませんか。',
        highlight: const TextRange(start: 2, end: 6),
        furigana: false,
        theme: ThemeData(colorScheme: const ColorScheme.dark(), useMaterial3: true),
      );
      final text = tester.widget<Text>(find.byType(Text));
      final spans = (text.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(spans.map((s) => s.text), ['飲み', 'ませんか', '。']);
      final dark = scheme(tester);
      expect(spans[1].style?.backgroundColor, dark.primaryContainer);
      expect(spans[1].style?.color, dark.onPrimaryContainer);
      expect(spans[1].style?.fontWeight, FontWeight.bold);
    });

    testWidgets('ruby sai cú pháp: hiển thị nguyên văn, không crash dù có highlight', (tester) async {
      await pumpRuby(tester, '{食|た べる', highlight: const TextRange(start: 0, end: 1));
      expect(find.text('{食|た べる'), findsOneWidget);
    });
  });

  group('GrammarDetailScreen 3 tab', () {
    late FakeFeedbackService feedback;

    Future<void> pumpDetail(WidgetTester tester, String uid, {List<Override> overrides = const []}) async {
      feedback = FakeFeedbackService();
      // Màn đủ cao để nút "Câu tiếp" nằm trong vùng hiển thị.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appEnvProvider.overrideWithValue(appEnvFor(env)),
            audioPlayerServiceProvider.overrideWithValue(FakeAudioService()),
            feedbackServiceProvider.overrideWithValue(feedback),
            ...overrides,
          ],
          child: MaterialApp(home: GrammarDetailScreen(grammarUid: uid)),
        ),
      );
      await pumpUntil(tester, find.byKey(const ValueKey('grammar_pattern')));
    }

    Future<void> openTab(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    testWidgets('tab Hiểu nhanh có pattern, cấu trúc, giải thích, Thêm vào ôn tập; không có khung so sánh', (
      tester,
    ) async {
      await installLegacySample(tester, env);
      await pumpDetail(tester, 'n5s_g_0001');
      expect(find.text('～は～です'), findsOneWidget);
      expect(find.text('N1 は N2 です'), findsOneWidget);
      expect(find.byKey(const ValueKey('grammar_usage')), findsOneWidget);
      expect(find.byKey(const ValueKey('add_review')), findsOneWidget);
      expect(find.byKey(const ValueKey('grammar_compare')), findsNothing);
      await finish(tester);
    });

    testWidgets('tab Ví dụ & So sánh: ví dụ ruby có cụm ngữ pháp được tô + khung so sánh', (tester) async {
      await installLegacySample(tester, env);
      await pumpDetail(tester, 'n5s_g_0001');
      await openTab(tester, 'grammar_tab_examples');
      expect(find.byKey(const ValueKey('grammar_compare')), findsOneWidget);
      expect(find.text('わたし'), findsOneWidget);
      final bg = Theme.of(tester.element(find.byKey(const ValueKey('grammar_compare')))).colorScheme.primaryContainer;
      final marked = find.byWidgetPredicate(
        (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == bg,
      );
      // Mỗi ví dụ của ～は～です tô đúng "です" (2 ký tự) -> 2 ví dụ x 2 ký tự.
      expect(marked, findsNWidgets(4));
      await finish(tester);
    });

    testWidgets('tab Luyện ngay: trả lời đúng mcq -> combo/feedback, không vào Sổ lỗi sai', (tester) async {
      await installLegacySample(tester, env);
      // Mẫu trong gói mẫu chỉ có 1 câu; gộp câu của 2 mẫu (dữ liệu thật) để thử combo.
      final qs = (await tester.runAsync(
        () => ContentRepository(env.content).exercisesLinkedTo({'n5s_g_0001', 'n5s_g_0002'}),
      ))!;
      expect(qs.length, 2);
      await pumpDetail(tester, 'n5s_g_0001', overrides: [exercisesProvider.overrideWith((ref, scope) async => qs)]);
      await openTab(tester, 'grammar_tab_practice');
      await pumpUntil(tester, find.byKey(const ValueKey('option_0')));
      expect(find.text('Câu 1/${qs.length}'), findsOneWidget);

      for (var i = 0; i < qs.length; i++) {
        await tester.tap(find.byKey(ValueKey('option_${(qs[i] as McqQuestion).correctAnswer}')));
        await tester.pump();
        expect(find.byKey(const ValueKey('result_correct')), findsOneWidget);
        if (i == 1) expect(tester.widget<Text>(find.byKey(const ValueKey('combo_badge'))).data, 'x2');
        await tester.tap(find.byKey(const ValueKey('next_button')));
        await tester.pump();
      }
      expect(find.byKey(const ValueKey('summary')), findsOneWidget);
      expect(find.text('Hoàn thành: ${qs.length}/${qs.length} câu đúng'), findsOneWidget);
      expect(feedback.calls, ['correct', 'correct', 'sessionDone'], reason: 'feedback M6 hoạt động trong tab');
      for (final q in qs) {
        expect(await tester.runAsync(() => mistakes().get(q.uid)), isNull);
      }
      await finish(tester);
    });

    testWidgets('tab Luyện ngay: trả lời sai -> Sổ lỗi sai source=drill, feedback sai', (tester) async {
      await installLegacySample(tester, env);
      await pumpDetail(tester, 'n5s_g_0001');
      await openTab(tester, 'grammar_tab_practice');
      await pumpUntil(tester, find.byKey(const ValueKey('option_0')));
      // n5s_q_p01: đáp án đúng là は (index 1) -> chọn を.
      await tester.tap(find.byKey(const ValueKey('option_0')));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
      expect(find.byKey(const ValueKey('result_wrong')), findsOneWidget);
      expect(feedback.calls, ['wrong']);
      final row = await tester.runAsync(() => mistakes().get('n5s_q_p01'));
      expect((row!.source, row.wrongCount, row.isResolved), ('drill', 1, false));
      expect(MistakeRepository.itemUidsOf(row), contains('n5s_g_0001'));

      // Chuyển tab rồi quay lại: tiến độ làm bài được giữ nguyên.
      await openTab(tester, 'grammar_tab_quick');
      await openTab(tester, 'grammar_tab_practice');
      expect(find.byKey(const ValueKey('result_wrong')), findsOneWidget);
      await finish(tester);
    });

    testWidgets('mẫu không có bài tập: báo "Chưa có bài tập" + nút Thêm vào ôn tập', (tester) async {
      await installLegacySample(tester, env);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appEnvProvider.overrideWithValue(appEnvFor(env)),
            audioPlayerServiceProvider.overrideWithValue(FakeAudioService()),
            feedbackServiceProvider.overrideWithValue(FakeFeedbackService()),
            exercisesProvider.overrideWith((ref, scope) async => <Question>[]),
          ],
          child: const MaterialApp(home: GrammarDetailScreen(grammarUid: 'n5s_g_0001')),
        ),
      );
      await pumpUntil(tester, find.byKey(const ValueKey('grammar_pattern')));
      await openTab(tester, 'grammar_tab_practice');
      await pumpUntil(tester, find.byKey(const ValueKey('grammar_no_exercises')));
      expect(find.text('Chưa có bài tập cho mẫu này'), findsOneWidget);
      expect(find.byKey(const ValueKey('add_review')), findsOneWidget);
      expect(find.byKey(const ValueKey('grammar_exercises')), findsNothing);
      await finish(tester);
    });
  });
}
