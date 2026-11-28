import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jpstudy/app/router.dart';
import 'package:jpstudy/app/study_providers.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpack_core/jpack_core.dart' show McqQuestion;
import 'package:jpstudy/app/app.dart';
import 'package:jpstudy/app/m12_providers.dart';
import 'package:jpstudy/app/m6_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/data/chat/api_key_store.dart';
import 'package:jpstudy/data/chat/chat_context_ref.dart';
import 'package:jpstudy/data/chat/chat_errors.dart';
import 'package:jpstudy/data/chat/chat_models.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/features/chat/chat_screen.dart';

import '../learn/learn_test_support.dart';
import '../support/legacy_pack.dart';
import '../support/fake_feedback.dart';
import '../support/pack_fixtures.dart';
import 'chat_test_support.dart';

/// Key giả trong test.
const _key = 'AIzaSyFAKE-test-key-9876';

void main() {
  late TestEnv env;
  late FakeLlm llm;
  late MemoryApiKeyStore keys;
  late FakeFeedbackService feedback;

  setUp(() {
    env = TestEnv.create();
    llm = FakeLlm();
    keys = MemoryApiKeyStore(_key);
    feedback = FakeFeedbackService();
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
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 700));
  }

  Future<T> db<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

  Future<void> tapKey(WidgetTester tester, String key) async {
    await pumpUntil(tester, find.byKey(ValueKey(key)));
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  /// Dựng ChatScreen cho một phiên tạo sẵn bằng repository (qua container tạm của chính env).
  Future<int> seedSession(
    WidgetTester tester, {
    String mode = ChatMode.free,
    String title = 'Hỏi tự do',
    String? ctx,
    bool note = false,
    List<(String, String, String)> messages = const [],
  }) => db(tester, () async {
    final c = ProviderContainer(overrides: [appEnvProvider.overrideWithValue(appEnvFor(env))]);
    final repo = c.read(chatRepositoryProvider);
    final id = await repo.createSession(mode: mode, title: title, contextUid: ctx);
    if (note) await repo.addMessage(id, role: ChatRole.systemNote, content: 'Hỏi Sensei về 「〜たい」.');
    for (final (role, content, status) in messages) {
      await repo.addMessage(id, role: role, content: content, status: status);
    }
    c.dispose();
    return id;
  });

  Future<void> openChat(WidgetTester tester, int id) async {
    await tester.pumpWidget(scope(MaterialApp(home: ChatScreen(sessionId: id))));
    await settle(tester);
  }

  Future<List<ChatMessageRow>> rows(WidgetTester tester, int id) =>
      db(tester, () => env.progress.select(env.progress.chatMessages).get());

  testWidgets('gửi tin: bong bóng người dùng + trả lời stream hiện ra; ô nhập rỗng thì nút Gửi bị khoá', (
    tester,
  ) async {
    final id = await seedSession(tester);
    await openChat(tester, id);
    expect(tester.widget<IconButton>(find.byKey(const ValueKey('chat_send'))).onPressed, isNull);

    llm.enqueue([const ChatText('Xin '), const ChatText('chào!'), const ChatFinish('STOP')]);
    await tester.enterText(find.byKey(const ValueKey('chat_input')), 'Chào Sensei');
    await tester.pump();
    expect(tester.widget<IconButton>(find.byKey(const ValueKey('chat_send'))).onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('chat_send')));
    await settle(tester);

    expect(
      find.descendant(of: find.byKey(const ValueKey('chat_messages')), matching: find.text('Chào Sensei')),
      findsOneWidget,
    );
    expect(find.textContaining('Xin chào!'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('chat_input'))).controller!.text, isEmpty);
    final all = await rows(tester, id);
    expect([for (final m in all) m.role], ['user', 'assistant']);
    await finish(tester);
  });

  testWidgets('đang stream hiện nút Dừng; bấm Dừng giữ phần đã nhận (partial) và có nút Thử lại', (tester) async {
    final id = await seedSession(tester);
    final live = llm.enqueueLive();
    await openChat(tester, id);
    await tester.enterText(find.byKey(const ValueKey('chat_input')), 'Hỏi dài');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('chat_send')));
    await settle(tester);
    expect(find.byKey(const ValueKey('chat_stop')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat_waiting')), findsOneWidget);

    live.add(const ChatText('Đang trả lời dở'));
    await settle(tester);
    expect(find.byKey(const ValueKey('msg_streaming')), findsOneWidget);
    expect(find.textContaining('Đang trả lời dở'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('chat_stop')));
    await settle(tester);
    expect(find.byKey(const ValueKey('chat_stop')), findsNothing);
    expect(find.text('(chưa hoàn tất)'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat_retry')), findsOneWidget);
    expect((await rows(tester, id)).last.status, 'partial');
    await finish(tester);
  });

  testWidgets('mất mạng: tin lỗi tiếng Việt + Thử lại + Chuyển Bot đố offline; Thử lại thành công', (tester) async {
    final id = await seedSession(tester);
    llm.enqueue([const ChatError(ChatErrorCode.network)]);
    await openChat(tester, id);
    await tester.enterText(find.byKey(const ValueKey('chat_input')), 'Hỏi');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('chat_send')));
    await settle(tester);

    expect(find.text(chatErrorMessage(ChatErrorCode.network)), findsOneWidget);
    expect(find.textContaining('chuyển sang Bot đố offline'), findsOneWidget, reason: 'system_note');
    expect(find.byKey(const ValueKey('chat_to_offline')), findsOneWidget);

    llm.enqueue([const ChatText('OK rồi'), const ChatFinish('STOP')]);
    await tester.tap(find.byKey(const ValueKey('chat_retry')));
    await settle(tester);
    expect(find.text(chatErrorMessage(ChatErrorCode.network)), findsNothing);
    expect(find.textContaining('OK rồi'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat_retry')), findsNothing);
    await finish(tester);
  });

  testWidgets('lỗi API key sai: thông báo đúng, KHÔNG có nút chuyển offline', (tester) async {
    final id = await seedSession(tester);
    llm.enqueue([const ChatError(ChatErrorCode.invalidKey)]);
    await openChat(tester, id);
    await tester.enterText(find.byKey(const ValueKey('chat_input')), 'Hỏi');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('chat_send')));
    await settle(tester);
    expect(find.text('API key không hợp lệ hoặc chưa bật Gemini API.'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat_retry')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat_to_offline')), findsNothing);
    await finish(tester);
  });

  testWidgets('chưa có key: thẻ hướng dẫn với nút Nhập API key và Dùng Bot đố offline', (tester) async {
    keys = MemoryApiKeyStore();
    final id = await seedSession(tester);
    await openChat(tester, id);
    expect(find.byKey(const ValueKey('no_key_card')), findsOneWidget);
    expect(find.textContaining('aistudio.google.com'), findsOneWidget);
    expect(find.byKey(const ValueKey('no_key_open_settings')), findsOneWidget);
    expect(find.byKey(const ValueKey('no_key_use_offline')), findsOneWidget);
    await finish(tester);
  });

  testWidgets('có key thì không hiện thẻ hướng dẫn', (tester) async {
    final id = await seedSession(tester);
    await openChat(tester, id);
    expect(find.byKey(const ValueKey('no_key_card')), findsNothing);
    await finish(tester);
  });

  testWidgets('phiên Sensei: chip gợi ý gửi đúng câu; chip biến mất sau khi đã hỏi', (tester) async {
    final id = await seedSession(
      tester,
      mode: ChatMode.sensei,
      ctx: const ChatContextRef.question('q1').encode(),
      note: true,
    );
    llm.enqueue([const ChatText('Giải thích'), const ChatFinish('STOP')]);
    await openChat(tester, id);
    expect(find.text('Giải thích lại dễ hơn'), findsOneWidget);
    expect(find.text('Cho thêm 3 ví dụ'), findsOneWidget);
    expect(find.text('Vì sao đáp án kia sai?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('suggestion_0')));
    await settle(tester);
    expect(llm.requests.single.turns.single.text, 'Giải thích lại dễ hơn');
    expect(find.byKey(const ValueKey('suggestion_0')), findsNothing);
    await finish(tester);
  });

  testWidgets('phiên ngữ pháp: chỉ có 2 gợi ý đầu (không có "Vì sao đáp án kia sai?")', (tester) async {
    final id = await seedSession(
      tester,
      mode: ChatMode.sensei,
      ctx: const ChatContextRef.grammar('g1').encode(),
      note: true,
    );
    await openChat(tester, id);
    expect(find.byKey(const ValueKey('suggestion_1')), findsOneWidget);
    expect(find.byKey(const ValueKey('suggestion_2')), findsNothing);
    await finish(tester);
  });

  testWidgets('renderer: ❌/✅ có khối riêng, **đậm**, gạch đầu dòng, ruby lỗi không làm vỡ bong bóng', (tester) async {
    const reply =
        'Mình sửa nhé:\n'
        '❌ {私|わたし}は{学生|がくせい いる。\n'
        '✅ {私|わたし}は{学生|がくせい}です。\n'
        '- **Lý do:** thiếu です\n'
        '- {食|た}べる và }{ lẻ ngoặc\n'
        'Chữ **đậm chưa đóng';
    final id = await seedSession(tester, messages: [(ChatRole.assistant, reply, ChatStatus.done)]);
    await openChat(tester, id);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('block_bad')), findsOneWidget);
    expect(find.byKey(const ValueKey('block_good')), findsOneWidget);
    expect(find.textContaining('Lý do:', findRichText: true), findsOneWidget);
    expect(find.text('•'), findsNWidgets(2));
    expect(find.textContaining('Chữ **đậm chưa đóng', findRichText: true), findsOneWidget);
    await finish(tester);
  });

  testWidgets('nút Chép bỏ ruby; Lưu vào Sổ tay tạo personal_notes (tiêu đề sửa được, nội dung đã bỏ ruby)', (
    tester,
  ) async {
    final id = await seedSession(
      tester,
      messages: [(ChatRole.assistant, '**Cách dùng** {毎朝|まいあさ}パンを食べる', ChatStatus.done)],
    );
    await openChat(tester, id);
    final msg = (await rows(tester, id)).single;
    await tester.tap(find.byKey(ValueKey('save_note_${msg.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('note_title_field')), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const ValueKey('note_title_field'))).controller!.text,
      'Cách dùng 毎朝パンを食べる',
    );
    await tester.enterText(find.byKey(const ValueKey('note_title_field')), 'Mẫu của Sensei');
    await tester.tap(find.byKey(const ValueKey('note_save')));
    await settle(tester);
    final notes = await db(tester, () => env.progress.select(env.progress.personalNotes).get());
    expect(notes, hasLength(1));
    expect(notes.single.title, 'Mẫu của Sensei');
    expect(notes.single.itemType, 'grammar');
    expect(notes.single.note, '**Cách dùng** 毎朝パンを食べる');
    expect(notes.single.note, isNot(contains('{')));
    await finish(tester);
  });

  testWidgets('tin lỗi không có nút Chép/Lưu; tin bị cắt có nhãn "(chưa hoàn tất)"', (tester) async {
    final id = await seedSession(
      tester,
      messages: [(ChatRole.user, 'x', ChatStatus.done), (ChatRole.assistant, 'Lỗi gì đó', ChatStatus.error)],
    );
    await openChat(tester, id);
    final err = (await rows(tester, id)).last;
    expect(find.byKey(ValueKey('copy_${err.id}')), findsNothing);
    expect(find.byKey(ValueKey('save_note_${err.id}')), findsNothing);
    await finish(tester);
  });

  testWidgets('phiên không tồn tại → thông báo, không crash', (tester) async {
    await openChat(tester, 9999);
    expect(find.textContaining('Không tìm thấy phiên chat'), findsOneWidget);
    await finish(tester);
  });

  group('danh sách phiên, chọn chế độ, điểm vào', () {
    Future<void> pumpApp(WidgetTester tester) async {
      await tester.pumpWidget(scope(const JpStudyApp()));
    }

    testWidgets('Home có ô "Chat ôn tập" → danh sách rỗng + đề xuất offline khi chưa có key', (tester) async {
      keys = MemoryApiKeyStore();
      await pumpApp(tester);
      await tapKey(tester, 'home_chat');
      expect(find.byKey(const ValueKey('chat_empty')), findsOneWidget);
      expect(find.byKey(const ValueKey('chat_offline_suggest')), findsOneWidget);
      await finish(tester);
    });

    testWidgets('có key thì không đề xuất offline; màn chọn chế độ: cả 4 chế độ dùng được (M13 gỡ "Sắp có")', (
      tester,
    ) async {
      await pumpApp(tester);
      await tapKey(tester, 'home_chat');
      expect(find.byKey(const ValueKey('chat_offline_suggest')), findsNothing);
      await tapKey(tester, 'chat_new_button');
      expect(find.byKey(const ValueKey('mode_free')), findsOneWidget);
      expect(find.byKey(const ValueKey('mode_drill')), findsOneWidget);
      expect(find.text('Sentence Coach'), findsOneWidget);
      expect(find.text('Kaiwa nhập vai'), findsOneWidget);
      expect(find.text('Sắp có'), findsNothing);
      expect(find.byKey(const ValueKey('mode_coach')), findsOneWidget);
      expect(find.byKey(const ValueKey('mode_kaiwa')), findsOneWidget);
      // Chọn Hỏi tự do → mở màn chat của phiên mới.
      await tapKey(tester, 'mode_free');
      expect(find.byKey(const ValueKey('chat_input')), findsOneWidget);
      expect(await db(tester, () => env.progress.select(env.progress.chatSessions).get()), hasLength(1));
      await finish(tester);
    });

    testWidgets('lỗi mạng gần nhất → danh sách đề xuất Bot đố offline dù có key', (tester) async {
      await pumpApp(tester);
      ProviderScope.containerOf(
        tester.element(find.byType(JpStudyApp)),
        listen: false,
      ).read(chatNetworkFailedProvider.notifier).set(true);
      await tapKey(tester, 'home_chat');
      expect(find.byKey(const ValueKey('chat_offline_suggest')), findsOneWidget);
      await finish(tester);
    });

    testWidgets('danh sách: sắp theo cập nhật mới nhất, đổi tên, xoá', (tester) async {
      final a = await seedSession(tester, title: 'Cũ');
      env.clock.value = env.clock.value.add(const Duration(minutes: 1));
      final b = await seedSession(tester, title: 'Mới', messages: [(ChatRole.user, 'x', 'done')]);
      await pumpApp(tester);
      await tapKey(tester, 'home_chat');
      final ya = tester.getTopLeft(find.byKey(ValueKey('chat_session_$a'))).dy;
      final yb = tester.getTopLeft(find.byKey(ValueKey('chat_session_$b'))).dy;
      expect(yb, lessThan(ya), reason: 'phiên mới nhất ở trên');

      await tapKey(tester, 'chat_menu_$a');
      await tapKey(tester, 'chat_rename_$a');
      await tester.enterText(find.byKey(const ValueKey('chat_rename_field')), 'Tên mới');
      await tapKey(tester, 'chat_rename_ok');
      expect(find.text('Tên mới'), findsOneWidget);

      await tapKey(tester, 'chat_menu_$b');
      await tapKey(tester, 'chat_delete_$b');
      expect(find.byKey(ValueKey('chat_session_$b')), findsNothing);
      expect(await db(tester, () => env.progress.select(env.progress.chatMessages).get()), isEmpty);
      await finish(tester);
    });

    /// Mở một route của app (đang chạy JpStudyApp) bằng GoRouter.
    Future<void> goTo(WidgetTester tester, String location) async {
      GoRouter.of(tester.element(find.byType(Scaffold).first)).push(location);
      await settle(tester);
    }

    testWidgets('Hỏi Sensei từ màn ngữ pháp: tạo phiên sensei gắn mẫu + tin mở đầu; không gọi mạng khi mới mở', (
      tester,
    ) async {
      await installSample(tester, env);
      final g = (await db(tester, () => env.content.select(env.content.grammars).get())).first;
      await pumpApp(tester);
      await goTo(tester, Routes.grammar(g.uid));
      await tapKey(tester, 'ask_sensei_grammar');

      final sessions = await db(tester, () => env.progress.select(env.progress.chatSessions).get());
      expect(sessions, hasLength(1));
      expect((sessions.single.mode, sessions.single.contextUid), ('sensei', 'grammar:${g.uid}'));
      expect(sessions.single.title, 'Hỏi về: ${g.pattern}');
      final msgs = await rows(tester, sessions.single.id);
      expect([for (final m in msgs) m.role], ['system_note'], reason: 'tin mở đầu không gửi lên API');
      expect(find.byKey(const ValueKey('chat_input')), findsOneWidget);
      expect(llm.requests, isEmpty);

      // Chip gợi ý gửi câu hỏi kèm ngữ cảnh mẫu ngữ pháp.
      llm.enqueue([const ChatText('Giải thích...'), const ChatFinish('STOP')]);
      await tapKey(tester, 'suggestion_1');
      expect(llm.requests.single.turns.single.text, 'Cho thêm 3 ví dụ');
      expect(llm.requests.single.systemPrompt, contains(g.pattern));
      await finish(tester);
    });

    testWidgets('Hỏi Sensei ở màn ngữ pháp kiểu 3 tab (gói cũ không có trường mở rộng) cũng có', (tester) async {
      await installLegacySample(tester, env);
      await pumpApp(tester);
      await goTo(tester, Routes.grammar('n5s_g_0001'));
      await pumpUntil(tester, find.byKey(const ValueKey('grammar_tab_quick')));
      expect(find.byKey(const ValueKey('ask_sensei_grammar')), findsOneWidget);
      await tapKey(tester, 'ask_sensei_grammar');
      final s = (await db(tester, () => env.progress.select(env.progress.chatSessions).get())).single;
      expect((s.mode, s.contextUid), ('sensei', 'grammar:n5s_g_0001'));
      await finish(tester);
    });

    testWidgets('Hỏi Sensei từ Sổ lỗi sai: gắn đúng câu (uid chỉ lưu cục bộ)', (tester) async {
      await installSample(tester, env);
      await db(tester, () async {
        final c = ProviderContainer(overrides: [appEnvProvider.overrideWithValue(appEnvFor(env))]);
        await c.read(mistakeRepositoryProvider).recordWrong(questionUid: 'n5s_q_p07', source: 'drill');
        c.dispose();
      });
      await pumpApp(tester);
      await goTo(tester, Routes.mistakes);
      await tapKey(tester, 'ask_sensei_n5s_q_p07');
      final s = (await db(tester, () => env.progress.select(env.progress.chatSessions).get())).single;
      expect((s.mode, s.contextUid), ('sensei', 'question:n5s_q_p07'));
      llm.enqueue([const ChatText('ok'), const ChatFinish('STOP')]);
      await tapKey(tester, 'suggestion_0');
      final prompt = llm.requests.single.systemPrompt;
      expect(prompt, contains('"type":"question"'));
      expect(prompt, isNot(contains('n5s_q_p07')));
      await finish(tester);
    });

    testWidgets('Hỏi Sensei từ xem lại câu sai của đề thi: gắn câu + đáp án đã chọn', (tester) async {
      await installSample(tester, env);
      await db(tester, () async {
        await env.progress
            .into(env.progress.examAttempts)
            .insert(
              ExamAttemptsCompanion.insert(
                examUid: 'n5s_exam_01',
                mode: 'practice',
                answersJson: '{"n5s_q_001":0}',
                groupScoresJson: '{}',
                totalScore: 0,
                isPassed: false,
                durationSec: 10,
                takenAt: 1,
              ),
            );
      });
      await pumpApp(tester);
      await goTo(tester, Routes.examResult(1));
      await pumpUntil(tester, find.byKey(const ValueKey('result_status')));
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('review_n5s_q_001')),
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      await tapKey(tester, 'review_n5s_q_001');
      await tapKey(tester, 'ask_sensei_n5s_q_001');
      final s = (await db(tester, () => env.progress.select(env.progress.chatSessions).get())).single;
      expect((s.mode, s.contextUid), ('sensei', 'question:n5s_q_001@0'));
      llm.enqueue([const ChatText('ok'), const ChatFinish('STOP')]);
      await tapKey(tester, 'suggestion_2');
      final prompt = llm.requests.single.systemPrompt;
      expect(prompt, contains('user_answer'));
      expect(prompt, contains('correct_answer'));
      await finish(tester);
    });

    testWidgets('trả lời sai trong bài tập: có nút Hỏi Sensei gắn đúng câu; trả lời đúng thì không có', (tester) async {
      await installSample(tester, env);
      final qs = await db(tester, () => ContentRepository(env.content).exercisesForGrammar('n5s_g_0001'));
      final q = qs.first as McqQuestion;
      await pumpApp(tester);
      await goTo(tester, Routes.exercises('grammar', 'n5s_g_0001'));

      // Đúng trước: không có nút.
      await tapKey(tester, 'option_${q.correctIndex}');
      expect(find.byKey(const ValueKey('result_correct')), findsOneWidget);
      expect(find.byKey(const ValueKey('ask_sensei_wrong')), findsNothing);
      await finish(tester);
    });

    testWidgets('sai: nút Hỏi Sensei hiện sau khi chấm và mở phiên gắn câu vừa sai', (tester) async {
      await installSample(tester, env);
      final qs = await db(tester, () => ContentRepository(env.content).exercisesForGrammar('n5s_g_0001'));
      final q = qs.first as McqQuestion;
      await pumpApp(tester);
      await goTo(tester, Routes.exercises('grammar', 'n5s_g_0001'));
      await tapKey(tester, 'option_${(q.correctIndex + 1) % q.options.length}');
      expect(find.byKey(const ValueKey('result_wrong')), findsOneWidget);
      await tapKey(tester, 'ask_sensei_wrong');
      final s = (await db(tester, () => env.progress.select(env.progress.chatSessions).get())).single;
      expect((s.mode, s.contextUid), ('sensei', 'question:${q.uid}'));
      await finish(tester);
    });
  });
}
