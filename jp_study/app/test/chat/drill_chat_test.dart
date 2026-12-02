import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart' show McqQuestion;
import 'package:jpstudy/app/m12_providers.dart';
import 'package:jpstudy/app/m6_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/app/study_providers.dart';
import 'package:jpstudy/data/chat/api_key_store.dart';
import 'package:jpstudy/data/chat/chat_models.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/mistakes/mistake_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart' show ChatMessageRow;
import 'package:jpstudy/data/quiz/quiz_generator.dart';
import 'package:jpstudy/features/chat/chat_screen.dart';

import '../learn/learn_test_support.dart';
import '../support/fake_feedback.dart';
import '../support/pack_fixtures.dart';
import 'chat_test_support.dart';

void main() {
  late TestEnv env;
  late FakeLlm llm;
  late FakeFeedbackService feedback;
  late MemoryApiKeyStore keys;

  setUp(() {
    env = TestEnv.create();
    llm = FakeLlm();
    feedback = FakeFeedbackService();
    keys = MemoryApiKeyStore('AIzaSyFAKE-drill-key');
  });
  tearDown(() async => env.dispose());

  Widget scope(Widget child) => ProviderScope(
    overrides: [
      appEnvProvider.overrideWithValue(appEnvFor(env)),
      audioPlayerServiceProvider.overrideWithValue(FakeAudioService()),
      feedbackServiceProvider.overrideWithValue(feedback),
      chatLlmClientProvider.overrideWithValue(llm),
      apiKeyStoreProvider.overrideWithValue(keys),
    ],
    child: child,
  );

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await pumpUntil(tester, find.byKey(ValueKey(key)));
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  Future<T> db<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

  Future<int> seedDrillSession(WidgetTester tester) => db(tester, () async {
    final c = ProviderContainer(overrides: [appEnvProvider.overrideWithValue(appEnvFor(env))]);
    final id = await c.read(chatRepositoryProvider).createSession(mode: ChatMode.mistakeDrill, title: 'Đố nhanh');
    c.dispose();
    return id;
  });

  Future<void> openChat(WidgetTester tester, int id) async {
    await tester.pumpWidget(scope(MaterialApp(home: ChatScreen(sessionId: id))));
    await settle(tester);
  }

  Future<MistakeRepository> mistakes(WidgetTester tester) async {
    final c = ProviderContainer(overrides: [appEnvProvider.overrideWithValue(appEnvFor(env))]);
    addTearDown(c.dispose);
    return c.read(mistakeRepositoryProvider);
  }

  Future<List<ChatMessageRow>> rows(WidgetTester tester) =>
      db(tester, () => env.progress.select(env.progress.chatMessages).get());

  /// Tìm chỉ số phương án có chữ [text] trên màn hình.
  int optionIndexWith(String text) {
    for (var i = 0; i < 4; i++) {
      if (find.descendant(of: find.byKey(ValueKey('option_$i')), matching: find.text(text)).evaluate().isNotEmpty) {
        return i;
      }
    }
    fail('không thấy phương án "$text"');
  }

  testWidgets('không có dữ liệu: bot báo chưa có câu để đố, không lỗi, không gọi mạng', (tester) async {
    final id = await seedDrillSession(tester);
    await openChat(tester, id);
    expect(find.textContaining('Chưa có câu nào để đố'), findsOneWidget);
    expect(find.byKey(const ValueKey('drill_again')), findsOneWidget);
    expect(llm.requests, isEmpty);
    await finish(tester);
  });

  testWidgets('đố đủ vòng: đúng → khen + resolved; sai → giải thích + tăng wrong_count; tổng kết; lịch sử được ghi', (
    tester,
  ) async {
    await installSample(tester, env);
    final repo = await mistakes(tester);
    final exercise =
        (await db(tester, () => ContentRepository(env.content).exercisesForGrammar('n5s_g_0001'))).first as McqQuestion;
    final quizUid = quizQuestionUid(QuizKind.wordToMeaning, 'n5s_v_0001');
    await db(tester, () async {
      await repo.recordWrong(questionUid: quizUid, source: MistakeSource.quiz, itemUids: ['n5s_v_0001']);
      env.clock.value = env.clock.value.add(const Duration(minutes: 5));
      await repo.recordWrong(questionUid: exercise.uid, source: MistakeSource.drill);
    });
    final id = await seedDrillSession(tester);
    await openChat(tester, id);

    // Câu 1 = câu mới sai nhất (bài tập ngữ pháp).
    expect(find.textContaining('Chào bạn! Mình sẽ đố bạn'), findsOneWidget);
    expect(find.textContaining('Câu 1/'), findsOneWidget);
    await pumpUntil(tester, find.byKey(ValueKey('bot_${exercise.uid}')));
    await tapKey(tester, 'option_${exercise.correctIndex}');
    expect(find.byKey(const ValueKey('result_correct')), findsOneWidget);
    expect(feedback.calls, ['correct']);
    expect(
      (await db(tester, () => repo.get(exercise.uid)))!.isResolved,
      isTrue,
      reason: 'đúng → resolved như luồng làm lại',
    );
    expect(find.textContaining('Chính xác! Giỏi lắm!'), findsOneWidget);
    expect(find.byKey(const ValueKey('drill_ask_sensei')), findsNothing, reason: 'đúng thì không gợi ý hỏi Sensei');

    await tapKey(tester, 'drill_next');
    expect(find.textContaining('Câu 2/'), findsOneWidget);
    expect(find.text('Xem tổng kết'), findsNothing);
    // Câu quiz: chọn một phương án SAI (đáp án đúng là "tôi").
    final wrong = (optionIndexWith('tôi') + 1) % 4;
    await tapKey(tester, 'option_$wrong');
    expect(find.byKey(const ValueKey('result_wrong')), findsOneWidget);
    expect(feedback.calls, ['correct', 'wrong']);
    final row = (await db(tester, () => repo.get(quizUid)))!;
    expect((row.wrongCount, row.isResolved), (2, false), reason: 'sai → recordWrong như luồng làm lại');
    expect(find.textContaining('Chưa đúng. Xem giải thích'), findsOneWidget);
    expect(find.byKey(const ValueKey('drill_ask_sensei')), findsOneWidget, reason: 'sai + có key → gợi ý hỏi Sensei');

    await tapKey(tester, 'drill_next');
    await pumpUntil(tester, find.byKey(const ValueKey('drill_again')));
    expect(find.textContaining('Xong rồi! Bạn trả lời đúng'), findsOneWidget);
    expect(feedback.count('sessionDone'), 1);

    // Lịch sử phiên: có hỏi/đáp, vai đúng, mọi tin 'done'.
    final all = await rows(tester);
    expect(all, isNotEmpty);
    expect(
      all.where((m) => m.role == 'user').map((m) => m.content),
      containsAll(['Mình trả lời đúng ✓', 'Mình trả lời sai ✗']),
    );
    expect(all.every((m) => m.status == 'done'), isTrue);
    expect(all.last.content, startsWith('Xong rồi!'));
    expect(llm.requests, isEmpty, reason: 'Bot đố offline không dùng mạng');

    // Mở lại phiên cũ: chỉ xem, không hỏi lại, có nút "Đố bộ mới".
    await openChat(tester, id);
    expect(find.byKey(const ValueKey('drill_again')), findsOneWidget);
    expect(find.byKey(const ValueKey('option_0')), findsNothing);
    expect(find.textContaining('Xong rồi! Bạn trả lời đúng'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('chưa có key: sai thì không có nút "Hỏi Sensei câu này"', (tester) async {
    keys = MemoryApiKeyStore();
    await installSample(tester, env);
    final repo = await mistakes(tester);
    final exercise =
        (await db(tester, () => ContentRepository(env.content).exercisesForGrammar('n5s_g_0001'))).first as McqQuestion;
    await db(tester, () => repo.recordWrong(questionUid: exercise.uid, source: MistakeSource.drill));
    final id = await seedDrillSession(tester);
    await openChat(tester, id);
    await tapKey(tester, 'option_${(exercise.correctIndex + 1) % exercise.options.length}');
    expect(find.byKey(const ValueKey('result_wrong')), findsOneWidget);
    expect(find.byKey(const ValueKey('drill_next')), findsOneWidget);
    expect(find.byKey(const ValueKey('drill_ask_sensei')), findsNothing);
    await finish(tester);
  });
}
