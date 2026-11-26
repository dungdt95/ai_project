import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/app.dart';
import 'package:go_router/go_router.dart';
import 'package:jpstudy/app/router.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/mistakes/mistake_repository.dart';
import 'package:jpstudy/data/quiz/quiz_generator.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';

import '../learn/learn_test_support.dart';
import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  late FakeAudioService audio;

  setUp(() {
    env = TestEnv.create();
    audio = FakeAudioService();
  });
  tearDown(() async => env.dispose());

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(providerScope(appEnvFor(env), audio, const JpStudyApp()));
  }

  // Gỡ cây widget để huỷ stream Drift trước khi test kết thúc.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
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

  Future<T> db<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

  Future<void> addCards(WidgetTester tester, int n) => db(tester, () async {
    final srs = SrsRepository(progress: env.progress, clock: env.clock);
    for (var i = 1; i <= n; i++) {
      await srs.addCard('n5s_v_${i.toString().padLeft(4, '0')}', 'vocab');
    }
  });

  MistakeRepository mistakes() => MistakeRepository(
    progress: env.progress,
    clock: env.clock,
    content: ContentRepository(env.content),
    srs: SrsRepository(progress: env.progress, clock: env.clock),
  );

  testWidgets('Home hiện số thẻ đến hạn + thẻ mới; ôn 1 thẻ: Hiện đáp án -> 4 nút có khoảng thời gian -> ghi DB', (
    tester,
  ) async {
    await installSample(tester, env);
    await addCards(tester, 3);
    await pumpApp(tester);
    await pumpUntil(tester, find.text('0 thẻ đến hạn · 3 thẻ mới hôm nay'));

    await tapKey(tester, 'home_review');
    await pumpUntil(tester, find.byKey(const ValueKey('hub_start')));
    expect(find.text('3 thẻ mới hôm nay'), findsOneWidget);
    await tapKey(tester, 'hub_start');

    await pumpUntil(tester, find.byKey(const ValueKey('show_answer')));
    expect(find.byKey(const ValueKey('card_back')), findsNothing, reason: 'chưa hiện đáp án');
    expect(find.byKey(const ValueKey('rate_3')), findsNothing);
    await tapKey(tester, 'show_answer');
    expect(find.byKey(const ValueKey('card_back')), findsOneWidget);
    for (final k in ['rate_1', 'rate_2', 'rate_3', 'rate_4']) {
      expect(find.byKey(ValueKey(k)), findsOneWidget);
    }
    expect(find.text('Quên'), findsOneWidget);
    expect(find.text('Khó'), findsOneWidget);
    expect(find.text('Tốt'), findsOneWidget);
    expect(find.text('Dễ'), findsOneWidget);
    // Thẻ mới: Quên 1 phút, Khó 5 phút, Tốt 10 phút, Dễ nhiều ngày.
    expect(find.text('1 phút'), findsOneWidget);
    expect(find.text('10 phút'), findsOneWidget);
    expect(find.textContaining('ngày'), findsOneWidget);

    await tapKey(tester, 'rate_3');
    final logs = await db(tester, () => env.progress.select(env.progress.reviewLogs).get());
    expect(logs.single.rating, 3);
    expect(logs.single.isCram, isFalse);
    final card = await db(tester, () => env.progress.getSrsCard('n5s_v_0001'));
    expect(card!.state, 1);
    expect(card.reps, 1);
    await finish(tester);
  });

  testWidgets('Cram Mode: chọn gói -> ôn 2 nút -> srs_cards không đổi, log is_cram', (tester) async {
    await installSample(tester, env);
    await addCards(tester, 2);
    final before = await db(tester, () => env.progress.select(env.progress.srsCards).get());
    await pumpApp(tester);
    await tapKey(tester, 'home_review');
    await tapKey(tester, 'hub_cram');
    await tapKey(tester, 'cram_pack_n5_sample');
    await tapKey(tester, 'show_answer');
    expect(find.byKey(const ValueKey('rate_2')), findsNothing, reason: 'Cram chỉ có 2 nút');
    await tapKey(tester, 'rate_3');
    await tapKey(tester, 'show_answer');
    await tapKey(tester, 'rate_1'); // Chưa nhớ -> quay lại cuối hàng đợi
    expect(find.byKey(const ValueKey('review_remaining')), findsOneWidget);
    expect(find.text('Còn 1 thẻ'), findsOneWidget);

    final after = await db(tester, () => env.progress.select(env.progress.srsCards).get());
    expect(after, before);
    final logs = await db(tester, () => env.progress.select(env.progress.reviewLogs).get());
    expect(logs, hasLength(2));
    expect(logs.every((l) => l.isCram), isTrue);
    await finish(tester);
  });

  testWidgets('Quick Quiz: sinh câu, chấm tức thì; câu sai tự vào Sổ lỗi sai (source = quiz)', (tester) async {
    await installSample(tester, env);
    await pumpApp(tester);
    await tapKey(tester, 'home_quiz');
    await tester.tap(find.text('5'));
    await tester.pump();
    await tapKey(tester, 'quiz_start');
    var wrong = 0;
    for (var i = 0; i < 5; i++) {
      await pumpUntil(tester, find.byKey(const ValueKey('option_0')));
      await tester.tap(find.byKey(const ValueKey('option_0')));
      await settle(tester);
      if (find.byKey(const ValueKey('result_wrong')).evaluate().isNotEmpty) wrong++;
      await tapKey(tester, 'next_button');
    }
    expect(find.byKey(const ValueKey('summary')), findsOneWidget);
    expect(find.text('Hoàn thành: ${5 - wrong}/5 câu đúng'), findsOneWidget);
    final rows = await db(tester, () => env.progress.select(env.progress.mistakeBank).get());
    expect(rows, hasLength(wrong));
    for (final r in rows) {
      expect(r.source, 'quiz');
      expect(r.questionUid, startsWith('quiz:meaning_word:'));
      expect(r.wrongCount, 1);
      expect(MistakeRepository.itemUidsOf(r), [r.questionUid.split(':').last]);
    }
    await finish(tester);
  });

  testWidgets('Quick Quiz: nguồn không đủ 4 mục -> thông báo tiếng Việt', (tester) async {
    // Chưa cài gói nào.
    await pumpApp(tester);
    await tapKey(tester, 'home_quiz');
    await tapKey(tester, 'quiz_start');
    await pumpUntil(tester, find.byKey(const ValueKey('quiz_error')));
    expect(find.textContaining('chưa đủ 4 mục'), findsOneWidget);
    await finish(tester);
  });

  Future<String> quizUid(WidgetTester tester) async {
    final uid = quizQuestionUid(QuizKind.wordToMeaning, 'n5s_v_0001');
    await db(tester, () => mistakes().recordWrong(questionUid: uid, source: 'quiz', itemUids: ['n5s_v_0001']));
    return uid;
  }

  testWidgets('Sổ lỗi sai: làm lại đúng -> đã giải quyết, biến khỏi danh sách', (tester) async {
    await installSample(tester, env);
    final uid = await quizUid(tester);
    await pumpApp(tester);
    await pumpUntil(tester, find.text('1 câu chưa giải quyết'));
    await tapKey(tester, 'home_mistakes');
    await tapKey(tester, 'retry_$uid');
    await pumpUntil(tester, find.byKey(const ValueKey('option_0')));
    await tester.tap(find.widgetWithText(OutlinedButton, 'tôi'));
    await settle(tester);
    expect(find.byKey(const ValueKey('result_correct')), findsOneWidget);
    final row = await db(tester, () => mistakes().get(uid));
    expect(row!.isResolved, isTrue);
    expect(row.wrongCount, 1);
    await finish(tester);
  });

  testWidgets('Sổ lỗi sai: làm lại sai -> wrong_count tăng, vẫn chưa giải quyết', (tester) async {
    await installSample(tester, env);
    final uid = await quizUid(tester);
    await pumpApp(tester);
    await tapKey(tester, 'home_mistakes');
    await tapKey(tester, 'retry_$uid');
    await pumpUntil(tester, find.byKey(const ValueKey('option_0')));
    // Chọn một phương án khác 'tôi'.
    for (final i in [0, 1, 2, 3]) {
      final b = find.byKey(ValueKey('option_$i'));
      final label = ((tester.widget<OutlinedButton>(b).child) as Text).data;
      if (label != 'tôi') {
        await tester.tap(b);
        break;
      }
    }
    await settle(tester);
    expect(find.byKey(const ValueKey('result_wrong')), findsOneWidget);
    final row = await db(tester, () => mistakes().get(uid));
    expect((row!.isResolved, row.wrongCount), (false, 2));
    await finish(tester);
  });

  testWidgets('Sổ lỗi sai: Đưa vào ôn tập tạo thẻ; nội dung không còn -> báo và cho xoá', (tester) async {
    await installSample(tester, env);
    final uid = await quizUid(tester);
    await db(tester, () => mistakes().recordWrong(questionUid: 'khong_con', source: 'exam'));
    await pumpApp(tester);
    await tapKey(tester, 'home_mistakes');
    await pumpUntil(tester, find.byKey(const ValueKey('mistake_gone')));
    expect(find.text('Nội dung không còn'), findsOneWidget);
    expect(find.byKey(const ValueKey('retry_khong_con')), findsNothing);

    await tapKey(tester, 'to_srs_$uid');
    expect(find.text('Đã thêm 1 thẻ vào ôn tập.'), findsOneWidget);
    expect(await db(tester, () => env.progress.getSrsCard('n5s_v_0001')), isNotNull);

    await tapKey(tester, 'delete_khong_con');
    await pumpUntil(tester, find.byKey(ValueKey('mistake_$uid')));
    expect(find.byKey(const ValueKey('mistake_gone')), findsNothing);
    expect(await db(tester, () => mistakes().get('khong_con')), isNull);
    await finish(tester);
  });

  testWidgets('Bài tập ngữ pháp: câu sai tự vào Sổ lỗi sai (source = drill, item = linked_uids)', (tester) async {
    await installSample(tester, env);
    await pumpApp(tester);
    await tapKey(tester, 'home_learn');
    await tapKey(tester, 'lesson_n5s_l_01');
    final route = GoRouter.of(tester.element(find.byType(Scaffold).first));
    unawaited(route.push(Routes.exercises('grammar', 'n5s_g_0007')));
    await settle(tester);
    await pumpUntil(tester, find.byKey(const ValueKey('piece_0')));
    // Câu n5s_q_p07: đúng là [3,0,2,1]; đặt [0,1,3,2] -> ô ★ (ô 3) chứa mảnh 3 nên sai.
    for (final p in [0, 1, 3, 2]) {
      await tester.tap(find.byKey(ValueKey('piece_$p')));
      await tester.pump();
    }
    await tester.tap(find.byKey(const ValueKey('check_button')));
    await settle(tester);
    expect(find.byKey(const ValueKey('result_wrong')), findsOneWidget);
    final row = await db(tester, () => mistakes().get('n5s_q_p07'));
    expect((row!.source, row.wrongCount, row.isResolved), ('drill', 1, false));
    expect(MistakeRepository.itemUidsOf(row), contains('n5s_g_0007'));
    await finish(tester);
  });

  testWidgets('Cài đặt: kéo thanh thẻ mới/ngày và mức nhớ lưu vào app_settings', (tester) async {
    await pumpApp(tester);
    await pumpUntil(tester, find.byKey(const ValueKey('home_learn')));
    await tester.scrollUntilVisible(find.text('Cài đặt'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Cài đặt'));
    await settle(tester);
    await tester.drag(find.byKey(const ValueKey('daily_new_slider')), const Offset(2000, 0));
    await settle(tester);
    expect(find.text('Thẻ mới mỗi ngày: 100'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('retention_slider')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byKey(const ValueKey('retention_slider')), const Offset(-2000, 0));
    await settle(tester);
    expect(find.text('Mức nhớ mong muốn: 70%'), findsOneWidget);
    expect(await db(tester, () => env.progress.getSetting('daily_new_cards')), '100');
    expect(await db(tester, () => env.progress.getSetting('target_retention')), '0.70');
    await finish(tester);
  });
}
