import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/app.dart';
import 'package:jpstudy/app/m11_providers.dart';
import 'package:jpstudy/app/m12_providers.dart';
import 'package:jpstudy/app/m13_providers.dart';
import 'package:jpstudy/app/m6_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/data/chat/api_key_store.dart';
import 'package:jpstudy/data/chat/chat_models.dart';
import 'package:jpstudy/data/chat/kaiwa_scenarios.dart';
import 'package:jpstudy/data/chat/prompts.dart';
import 'package:jpstudy/data/commute/commute_models.dart';
import 'package:jpstudy/data/commute/tts_service.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/features/chat/chat_screen.dart';

import '../learn/learn_test_support.dart';
import '../m11/commute_fakes.dart';
import '../support/fake_feedback.dart';
import '../support/pack_fixtures.dart';
import 'chat_test_support.dart';

/// TTS giả có ghi lại ngôn ngữ; `speak` chỉ hoàn tất khi `stop()` (giống đọc thật đang chạy).
class RecordingTts implements TtsService {
  RecordingTts({this.japanese = true});

  bool japanese;
  final spoken = <(String, String)>[];
  int stops = 0;
  Completer<void>? _current;

  @override
  Future<bool> isVietnameseAvailable() async => false;

  @override
  Future<bool> isLanguageAvailable(String lang) async => lang == 'ja-JP' && japanese;

  @override
  Future<void> speak(String text, {double speed = 1.0, String lang = 'vi-VN'}) {
    spoken.add((lang, text));
    final c = _current = Completer<void>();
    return c.future;
  }

  @override
  Future<void> stop() async {
    stops++;
    final c = _current;
    if (c != null && !c.isCompleted) c.complete();
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  late TestEnv env;
  late FakeLlm llm;
  late MemoryApiKeyStore keys;
  late RecordingTts tts;
  late FakeCommutePlayer commute;

  setUp(() {
    env = TestEnv.create();
    llm = FakeLlm();
    keys = MemoryApiKeyStore('AIzaSyFAKE-test-key-1111');
    tts = RecordingTts();
    commute = FakeCommutePlayer();
  });
  tearDown(() async => env.dispose());

  Widget scope(Widget child) => ProviderScope(
    overrides: [
      appEnvProvider.overrideWithValue(appEnvFor(env)),
      audioPlayerServiceProvider.overrideWithValue(FakeAudioService()),
      feedbackServiceProvider.overrideWithValue(FakeFeedbackService()),
      chatLlmClientProvider.overrideWithValue(llm),
      apiKeyStoreProvider.overrideWithValue(keys),
      speechTtsProvider.overrideWithValue(tts),
      commutePlayerProvider.overrideWithValue(commute),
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

  Future<void> seedCards(WidgetTester tester, List<(String, String)> cards) => db(tester, () async {
    final now = env.clock.now().millisecondsSinceEpoch;
    for (final (uid, type) in cards) {
      await env.progress
          .into(env.progress.srsCards)
          .insertOnConflictUpdate(
            SrsCardsCompanion.insert(
              itemUid: uid,
              itemType: type,
              dueAt: now - 86400000,
              createdAt: now,
              state: const Value(2),
            ),
          );
    }
  });

  Future<void> openModes(WidgetTester tester) async {
    await tester.pumpWidget(scope(const JpStudyApp()));
    await tapKey(tester, 'home_chat');
    await tapKey(tester, 'chat_new_button');
  }

  Future<List<ChatMessageRow>> rows(WidgetTester tester) =>
      db(tester, () => env.progress.select(env.progress.chatMessages).get());

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const ValueKey('chat_input')), text);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('chat_send')));
    await settle(tester);
  }

  group('không có API key: Coach/Kaiwa không vào được', () {
    for (final mode in ['mode_coach', 'mode_kaiwa']) {
      testWidgets('$mode → hướng dẫn + Nhập API key + Dùng Bot đố offline, không tạo phiên', (tester) async {
        keys = MemoryApiKeyStore();
        await openModes(tester);
        await tapKey(tester, mode);
        expect(find.byKey(const ValueKey('need_key_sheet')), findsOneWidget);
        expect(find.byKey(const ValueKey('no_key_open_settings')), findsOneWidget);
        expect(find.byKey(const ValueKey('no_key_use_offline')), findsOneWidget);
        expect(find.text('Nhập API key'), findsOneWidget);
        expect(find.text('Dùng Bot đố offline'), findsOneWidget);
        expect(await db(tester, () => env.progress.select(env.progress.chatSessions).get()), isEmpty);
        await tapKey(tester, 'no_key_use_offline');
        final s = await db(tester, () => env.progress.select(env.progress.chatSessions).get());
        expect([for (final x in s) x.mode], [ChatMode.mistakeDrill]);
        await finish(tester);
      });
    }
  });

  testWidgets('Coach: chưa có thẻ nào để luyện → thông báo, không tạo phiên', (tester) async {
    await openModes(tester);
    await tapKey(tester, 'mode_coach');
    expect(find.textContaining('Chưa có từ vựng hay mẫu ngữ pháp'), findsOneWidget);
    expect(await db(tester, () => env.progress.select(env.progress.chatSessions).get()), isEmpty);
    await finish(tester);
  });

  testWidgets('Coach: giới thiệu mục (ruby), chấm → chip đánh giá, Mục tiếp theo đổi mục', (tester) async {
    await installSample(tester, env);
    await seedCards(tester, [('n5s_v_0002', 'vocab'), ('n5s_g_0001', 'grammar')]);
    await openModes(tester);
    await tapKey(tester, 'mode_coach');
    expect(find.byKey(const ValueKey('coach_next')), findsOneWidget);
    expect(find.textContaining('Hãy viết 1 câu tiếng Nhật'), findsNothing); // ghi chú ruby vẽ từng dòng bằng RubyText
    expect(find.byKey(const ValueKey('suggestion_0')), findsNothing, reason: 'Coach không có chip gợi ý');
    var msgs = await rows(tester);
    expect(msgs.single.role, ChatRole.systemNote);
    expect(msgs.single.content, contains('Luyện đặt câu'));

    llm.enqueue([
      const ChatText('Đánh giá: Gần đúng\n❌ 私は学生いる。\n✅ 私は学生です。\nGiải thích: thiếu です.'),
      const ChatFinish('STOP'),
    ]);
    await send(tester, '私は学生いる。');
    msgs = await rows(tester);
    final reply = msgs.last;
    expect(reply.role, ChatRole.assistant);
    expect(find.byKey(ValueKey('coach_verdict_${reply.id}')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(ValueKey('coach_verdict_${reply.id}')), matching: find.text('Gần đúng')),
      findsOne,
    );
    expect(find.textContaining('Đánh giá:'), findsNothing, reason: 'dòng Đánh giá đã thành chip');
    expect(find.byKey(const ValueKey('block_bad')), findsOneWidget);

    // Trả lời không parse được → hiển thị bình thường, không chip.
    llm.enqueue([const ChatText('Câu hay đấy, tiếp tục nhé!'), const ChatFinish('STOP')]);
    await send(tester, '二つ目の文です。');
    final plain = (await rows(tester)).last;
    expect(find.byKey(ValueKey('coach_verdict_${plain.id}')), findsNothing);
    expect(find.text('Câu hay đấy, tiếp tục nhé!'), findsOneWidget);

    final before = (await db(tester, () => env.progress.select(env.progress.chatSessions).get())).single.contextUid;
    await tapKey(tester, 'coach_next');
    final after = (await db(tester, () => env.progress.select(env.progress.chatSessions).get())).single.contextUid;
    expect(after, isNot(before));
    final notes = (await rows(tester)).where((m) => m.role == ChatRole.systemNote).toList();
    expect(notes, hasLength(2));
    expect(notes.last.content, startsWith('Mục tiếp theo'));
    // Không ghi FSRS.
    expect(await db(tester, () => env.progress.select(env.progress.reviewLogs).get()), isEmpty);
    await finish(tester);
  });

  testWidgets('Kaiwa: chọn tình huống (8 thẻ) → tin mở đầu của bot, chip mẫu câu, Gợi ý/Kết thúc', (tester) async {
    await openModes(tester);
    await tapKey(tester, 'mode_kaiwa');
    for (final s in kaiwaScenarios) {
      await tester.scrollUntilVisible(find.byKey(ValueKey('kaiwa_${s.id}')), 200, scrollable: find.byType(Scrollable));
      expect(find.text(s.titleVi), findsOneWidget);
    }
    expect(find.text('N5'), findsWidgets);
    expect(find.text('N4'), findsWidgets);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pump();
    await tapKey(tester, 'kaiwa_restaurant');
    await pumpUntil(tester, find.byKey(const ValueKey('kaiwa_hint')));

    final msgs = await rows(tester);
    expect([for (final m in msgs) m.role], [ChatRole.systemNote, ChatRole.assistant]);
    await pumpUntil(tester, find.byKey(ValueKey('msg_${msgs.last.id}')));
    expect(find.byKey(const ValueKey('kaiwa_hint')), findsOneWidget);
    expect(find.byKey(const ValueKey('kaiwa_finish')), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      expect(find.byKey(ValueKey('suggestion_$i')), findsOneWidget);
    }

    // Bấm chip mẫu câu → gửi bản đã bỏ ruby như tin người dùng.
    llm.enqueue([const ChatText('かしこまりました。'), const ChatFinish('STOP')]);
    await tester.tap(find.byKey(const ValueKey('suggestion_0')));
    await settle(tester);
    final user = (await rows(tester)).where((m) => m.role == ChatRole.user).single;
    expect(user.content, 'ラーメンを一つください。');
    expect(llm.requests.single.turns.first.isUser, isTrue);

    llm.enqueue([const ChatText('- お{願|ねが}いします'), const ChatFinish('STOP')]);
    await tapKey(tester, 'kaiwa_hint');
    expect(llm.requests.last.turns.last.text, kaiwaHintRequest);
    llm.enqueue([const ChatText('Nhận xét...'), const ChatFinish('STOP')]);
    await tapKey(tester, 'kaiwa_finish');
    expect(llm.requests.last.turns.last.text, kaiwaFinishRequest);
    await finish(tester);
  });

  group('nút loa tiếng Nhật', () {
    Future<int> seedFree(WidgetTester tester, String reply) => db(tester, () async {
      final c = ProviderContainer(overrides: [appEnvProvider.overrideWithValue(appEnvFor(env))]);
      final repo = c.read(chatRepositoryProvider);
      final id = await repo.createSession(mode: ChatMode.free, title: 'Hỏi tự do');
      await repo.addMessage(id, role: ChatRole.user, content: 'Chào');
      await repo.addMessage(id, role: ChatRole.assistant, content: reply);
      c.dispose();
      return id;
    });

    Future<void> openChat(WidgetTester tester, int id) async {
      await tester.pumpWidget(scope(MaterialApp(home: ChatScreen(sessionId: id))));
      await settle(tester);
      await tester.pump(); // FutureProvider "có giọng ja-JP" cần thêm một khung để vẽ nút loa
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('có giọng ja-JP: đọc phần tiếng Nhật, dừng Nghe rảnh tay trước khi phát, bấm lại → dừng', (
      tester,
    ) async {
      final id = await seedFree(tester, 'Câu ví dụ:\n{私|わたし}は{学生|がくせい}です。\nSửa: dùng です.');
      commute.emit(const CommuteState(phase: CommutePhase.playing));
      await openChat(tester, id);
      final msgs = await rows(tester);
      final key = ValueKey('speak_${msgs.last.id}');
      expect(find.byKey(key), findsOneWidget);
      expect(find.byKey(ValueKey('speak_${msgs.first.id}')), findsNothing, reason: 'tin người dùng không có loa');

      await tester.tap(find.byKey(key));
      await tester.pump();
      await tester.pump();
      expect(tts.spoken, [('ja-JP', '私は学生です。')]);
      expect(commute.calls, contains('stop'));
      expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);

      await tester.tap(find.byKey(key));
      await tester.pump();
      await tester.pump();
      expect(tts.stops, greaterThanOrEqualTo(1));
      expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
      expect(tts.spoken, hasLength(1));
      await finish(tester);
    });

    testWidgets('máy không có giọng ja-JP → ẩn nút loa', (tester) async {
      tts.japanese = false;
      final id = await seedFree(tester, '{私|わたし}は{学生|がくせい}です。');
      await openChat(tester, id);
      expect(find.byIcon(Icons.volume_up_outlined), findsNothing);
      expect(find.byKey(const ValueKey('save_note_2')), findsOneWidget, reason: 'các nút khác vẫn còn');
      await finish(tester);
    });

    testWidgets('tin chỉ có tiếng Việt → không có nút loa', (tester) async {
      final id = await seedFree(tester, 'Chỉ là lời giải thích bằng tiếng Việt.');
      await openChat(tester, id);
      expect(find.byIcon(Icons.volume_up_outlined), findsNothing);
      await finish(tester);
    });
  });
}
