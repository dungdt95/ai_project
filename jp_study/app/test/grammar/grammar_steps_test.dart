import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/m6_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/app/study_providers.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/mistakes/mistake_question_resolver.dart';
import 'package:jpstudy/data/mistakes/mistake_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';
import 'package:jpstudy/features/learn/grammar/grammar_detail_screen.dart';
import 'package:jpstudy/features/mistakes/mistake_bank_screen.dart';

import '../learn/learn_test_support.dart';
import '../support/fake_feedback.dart';
import '../support/legacy_pack.dart';
import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  late FakeAudioService audio;

  setUp(() {
    env = TestEnv.create();
    audio = FakeAudioService();
  });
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

  void bigScreen(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pumpDetail(WidgetTester tester, String uid, Finder waitFor) async {
    bigScreen(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appEnvProvider.overrideWithValue(appEnvFor(env)),
          audioPlayerServiceProvider.overrideWithValue(audio),
          feedbackServiceProvider.overrideWithValue(FakeFeedbackService()),
        ],
        child: MaterialApp(home: GrammarDetailScreen(grammarUid: uid)),
      ),
    );
    await pumpUntil(tester, waitFor);
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('grammar_step_next')));
    await tester.pumpAndSettle();
  }

  group('luồng 4 bước (mẫu có extras)', () {
    testWidgets('hiện stepper 4 bước thay cho 3 tab; bước 1 là hội thoại có loa + nút ẩn nghĩa', (tester) async {
      await installSample(tester, env);
      await pumpDetail(tester, 'n5s_g_0001', find.byKey(const ValueKey('grammar_steps_pages')));
      for (final s in ['dialogue', 'decode', 'compare', 'practice']) {
        expect(find.byKey(ValueKey('grammar_step_$s')), findsOneWidget, reason: s);
      }
      expect(find.byKey(const ValueKey('grammar_tab_quick')), findsNothing);
      expect(find.byKey(const ValueKey('dialogue_line_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('dialogue_line_1')), findsOneWidget);
      expect(find.text('Rất vui được gặp bạn. Tôi là Tanaka.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dialogue_toggle_vi')));
      await tester.pump();
      expect(find.text('Rất vui được gặp bạn. Tôi là Tanaka.'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('dialogue_audio_0')));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      expect(audio.played.single, endsWith('n5s_g_0001_d1.mp3'));
      await finish(tester);
    });

    testWidgets('cụm highlight của hội thoại được tô', (tester) async {
      await installSample(tester, env);
      await pumpDetail(tester, 'n5s_g_0001', find.byKey(const ValueKey('dialogue_line_0')));
      final bg = Theme.of(tester.element(find.byKey(const ValueKey('dialogue_line_0')))).colorScheme.primaryContainer;
      final marked = find.descendant(
        of: find.byKey(const ValueKey('dialogue_line_0')),
        matching: find.byWidgetPredicate(
          (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == bg,
        ),
      );
      expect(marked, findsWidgets);
      await finish(tester);
    });

    testWidgets('bước 2: hộp biến đổi bấm từng bước, ví dụ, hộp ❌/✅; không còn TabBar', (tester) async {
      await installSample(tester, env);
      await pumpDetail(tester, 'n5s_g_0001', find.byKey(const ValueKey('grammar_steps_pages')));
      await next(tester);
      expect(find.byKey(const ValueKey('grammar_pattern')), findsOneWidget);
      expect(find.byKey(const ValueKey('add_review')), findsOneWidget);
      expect(find.byKey(const ValueKey('morph_box')), findsOneWidget);
      expect(find.byKey(const ValueKey('morph_step_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('morph_step_1')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('morph_next')));
      await tester.pump();
      expect(find.byKey(const ValueKey('morph_step_1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('morph_next')));
      await tester.pump();
      expect(find.byKey(const ValueKey('morph_reset')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('morph_chain_1')));
      await tester.pump();
      expect(find.byKey(const ValueKey('morph_step_1')), findsNothing, reason: 'đổi chuỗi → về bước đầu');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('mistake_wrong_0')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.byKey(const ValueKey('mistake_right_0')), findsOneWidget);
      await finish(tester);
    });

    testWidgets('bước 3: compare_notes dạng bảng → Table; dạng văn xuôi → khung chữ', (tester) async {
      await installSample(tester, env);
      await pumpDetail(tester, 'n5s_g_0007', find.byKey(const ValueKey('grammar_steps_pages')));
      await next(tester);
      await next(tester);
      expect(find.byKey(const ValueKey('grammar_compare_table')), findsOneWidget);
      expect(find.byKey(const ValueKey('grammar_compare')), findsNothing);
      await finish(tester);

      await pumpDetail(tester, 'n5s_g_0001', find.byKey(const ValueKey('grammar_steps_pages')));
      await next(tester);
      await next(tester);
      expect(find.byKey(const ValueKey('grammar_compare')), findsOneWidget);
      expect(find.byKey(const ValueKey('grammar_compare_table')), findsNothing);
      await finish(tester);
    });

    testWidgets('bước 4: chạy 3 drill (build → cloze → spot_error) rồi câu hỏi gói; sai → Sổ lỗi sai drill:*', (
      tester,
    ) async {
      await installSample(tester, env);
      await pumpDetail(tester, 'n5s_g_0001', find.byKey(const ValueKey('grammar_steps_pages')));
      await tester.tap(find.byKey(const ValueKey('grammar_step_practice')));
      await tester.pumpAndSettle();
      await pumpUntil(tester, find.byKey(const ValueKey('drill_build')));
      expect(find.text('Câu 1/4'), findsOneWidget, reason: '3 drill + 1 câu hỏi liên kết');

      // build: xếp đúng thứ tự gốc (0,1,2) → đúng.
      for (final i in [0, 1, 2]) {
        await tester.tap(find.byKey(ValueKey('drill_piece_$i')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const ValueKey('drill_check')));
      await tester.pump();
      expect(find.byKey(const ValueKey('result_correct')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('next_button')));
      await tester.pump();

      // cloze: đáp án đúng "は" ở index 2.
      expect(find.byKey(const ValueKey('drill_cloze')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('drill_option_2')));
      await tester.pump();
      expect(find.byKey(const ValueKey('result_correct')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('next_button')));
      await tester.pump();

      // spot_error: chạm nhầm mảnh 0 rồi chọn một cách sửa → sai.
      expect(find.byKey(const ValueKey('drill_spot')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('drill_chunk_0')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('drill_fix_0')));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
      expect(find.byKey(const ValueKey('result_wrong')), findsOneWidget);
      final row = await tester.runAsync(() => mistakes().get('drill:n5s_g_0001:2'));
      expect((row!.source, row.wrongCount, row.isResolved), ('drill', 1, false));
      expect(MistakeRepository.itemUidsOf(row), ['n5s_g_0001']);
      expect(
        await tester.runAsync(() => mistakes().get('drill:n5s_g_0001:0')),
        isNull,
        reason: 'drill đúng không vào sổ',
      );
      await finish(tester);
    });
  });

  group('lùi về hành vi cũ khi thiếu dữ liệu', () {
    testWidgets('gói cũ (không extras): giữ nguyên 3 tab M8, không có stepper', (tester) async {
      await installLegacySample(tester, env);
      await pumpDetail(tester, 'n5s_g_0001', find.byKey(const ValueKey('grammar_pattern')));
      expect(find.byKey(const ValueKey('grammar_tab_quick')), findsOneWidget);
      expect(find.byKey(const ValueKey('grammar_tab_examples')), findsOneWidget);
      expect(find.byKey(const ValueKey('grammar_tab_practice')), findsOneWidget);
      expect(find.byKey(const ValueKey('grammar_steps_pages')), findsNothing);
      await finish(tester);
    });

    testWidgets('extras chỉ có mini_drills: bỏ bước hội thoại, vẫn học được', (tester) async {
      await tester.runAsync(
        () async => env.importer.install(
          await env.buildSample(
            mutate: (src) {
              stripGrammarExtras(src);
              editJson(src, 'data/grammar.json', (json) {
                final g = (json! as List).cast<Map<String, Object?>>().first;
                g['mini_drills'] = [
                  {
                    'type': 'cloze',
                    'prompt_jp': '{私|わたし}（　）{学生|がくせい}です。',
                    'options': ['は', 'を'],
                    'correct_index': 0,
                    'explanation_vi': 'x',
                  },
                ];
                return json;
              });
            },
          ),
        ),
      );
      await pumpDetail(tester, 'n5s_g_0001', find.byKey(const ValueKey('grammar_steps_pages')));
      expect(find.byKey(const ValueKey('grammar_step_dialogue')), findsNothing);
      expect(find.byKey(const ValueKey('grammar_step_decode')), findsOneWidget);
      expect(find.byKey(const ValueKey('morph_box')), findsNothing);
      expect(find.byKey(const ValueKey('grammar_pattern')), findsOneWidget);
      await finish(tester);
    });
  });

  group('Sổ lỗi sai với drill:*', () {
    Future<MistakeRow?> record(WidgetTester tester, String uid) async {
      await tester.runAsync(
        () => mistakes().recordWrong(questionUid: uid, source: MistakeSource.drill, itemUids: ['n5s_g_0001']),
      );
      return tester.runAsync<MistakeRow?>(() => mistakes().get(uid));
    }

    testWidgets('resolver dựng lại drill; uid không còn → null (không crash)', (tester) async {
      await installSample(tester, env);
      final resolver = MistakeQuestionResolver(ContentRepository(env.content));
      final ok = (await record(tester, 'drill:n5s_g_0001:1'))!;
      final ref = await tester.runAsync(() => resolver.resolveDrill(ok));
      expect(ref!.drill.type, 'cloze');
      expect(await tester.runAsync(() => resolver.resolve(ok)), isNull, reason: 'drill không phải Question');

      for (final bad in ['drill:n5s_g_0001:9', 'drill:khong_co:0', 'drill:n5s_g_0001:x']) {
        final row = (await record(tester, bad))!;
        expect(await tester.runAsync(() => resolver.resolveDrill(row)), isNull, reason: bad);
        expect(await tester.runAsync(() => resolver.resolve(row)), isNull, reason: bad);
      }
      await finish(tester);
    });

    testWidgets('gói cũ (mẫu không còn extras): drill → "Nội dung không còn"', (tester) async {
      await installLegacySample(tester, env);
      final row = (await record(tester, 'drill:n5s_g_0001:0'))!;
      final resolver = MistakeQuestionResolver(ContentRepository(env.content));
      expect(await tester.runAsync(() => resolver.resolveDrill(row)), isNull);
      await finish(tester);
    });

    testWidgets('màn Sổ lỗi sai hiện drill, làm lại đúng → resolved', (tester) async {
      await installSample(tester, env);
      await record(tester, 'drill:n5s_g_0001:1');
      bigScreen(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appEnvProvider.overrideWithValue(appEnvFor(env)),
            audioPlayerServiceProvider.overrideWithValue(audio),
            feedbackServiceProvider.overrideWithValue(FakeFeedbackService()),
          ],
          child: const MaterialApp(home: MistakeBankScreen()),
        ),
      );
      await pumpUntil(tester, find.byKey(const ValueKey('mistake_drill:n5s_g_0001:1')));
      expect(find.byKey(const ValueKey('mistake_gone')), findsNothing);
      expect(find.text('Luyện nhanh ngữ pháp · sai 1 lần'), findsOneWidget);

      final entries = await tester.runAsync(() async {
        final container = ProviderScope.containerOf(tester.element(find.byType(MistakeBankScreen)));
        return container.read(mistakeEntriesProvider.future);
      });
      expect(entries!.single.drill, isNotNull);
      await tester.pumpWidget(const SizedBox());
      bigScreen(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appEnvProvider.overrideWithValue(appEnvFor(env)),
            audioPlayerServiceProvider.overrideWithValue(audio),
            feedbackServiceProvider.overrideWithValue(FakeFeedbackService()),
          ],
          child: MaterialApp(home: MistakeRetryScreen(entries: entries)),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('drill_option_2'))); // は
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      final after = await tester.runAsync(() => mistakes().get('drill:n5s_g_0001:1'));
      expect(after!.isResolved, isTrue);
      await finish(tester);
    });
  });
}
