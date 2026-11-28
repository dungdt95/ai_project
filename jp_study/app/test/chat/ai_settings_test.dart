import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jpstudy/app/app.dart';
import 'package:jpstudy/app/m12_providers.dart';
import 'package:jpstudy/app/m6_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/app/router.dart';
import 'package:jpstudy/data/chat/api_key_store.dart';
import 'package:jpstudy/data/chat/chat_errors.dart';
import 'package:jpstudy/data/chat/chat_models.dart';

import '../learn/learn_test_support.dart';
import '../support/fake_feedback.dart';
import '../support/pack_fixtures.dart';
import 'chat_test_support.dart';

/// Key giả trong test (không phải key thật).
const _key = 'AIzaSyFAKE-settings-key-ab12';

void main() {
  late TestEnv env;
  late FakeLlm llm;
  late MemoryApiKeyStore keys;

  setUp(() {
    env = TestEnv.create();
    llm = FakeLlm();
    keys = MemoryApiKeyStore();
  });
  tearDown(() async => env.dispose());

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appEnvProvider.overrideWithValue(appEnvFor(env)),
          audioPlayerServiceProvider.overrideWithValue(FakeAudioService()),
          feedbackServiceProvider.overrideWithValue(FakeFeedbackService()),
          chatLlmClientProvider.overrideWithValue(llm),
          apiKeyStoreProvider.overrideWithValue(keys),
        ],
        child: const JpStudyApp(),
      ),
    );
  }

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

  Future<void> openAiSettings(WidgetTester tester) async {
    // Màn cao để mọi mục Cài đặt nằm trong khung nhìn (không phải cuộn).
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await settle(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.settings);
    await settle(tester);
    await tapKey(tester, 'settings_ai');
    await pumpUntil(tester, find.byKey(const ValueKey('ai_key_status')));
  }

  Future<Map<String, String>> appSettings(WidgetTester tester) => db(tester, () => env.progress.allSettings());

  testWidgets('Cài đặt có mục "AI Sensei"; ban đầu chưa có key, nút Lưu/Kiểm tra/Xoá bị khoá', (tester) async {
    await openAiSettings(tester);
    expect(find.text('Chưa có key'), findsOneWidget);
    expect(find.textContaining('aistudio.google.com/apikey'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('ai_key_save'))).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(find.byKey(const ValueKey('ai_key_test'))).onPressed, isNull);
    expect(tester.widget<TextButton>(find.byKey(const ValueKey('ai_key_clear'))).onPressed, isNull);
    await finish(tester);
  });

  testWidgets('ô key ẩn ký tự; lưu → chỉ hiện 4 ký tự cuối; key nằm trong kho an toàn, KHÔNG ở progress.db', (
    tester,
  ) async {
    await openAiSettings(tester);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('ai_key_field'))).obscureText, isTrue);
    await tester.enterText(find.byKey(const ValueKey('ai_key_field')), '  $_key  ');
    await tester.pump();
    await tapKey(tester, 'ai_key_save');

    expect(await keys.read(), _key, reason: 'đã cắt khoảng trắng và lưu vào kho an toàn');
    final status = tester.widget<Text>(find.byKey(const ValueKey('ai_key_status'))).data!;
    expect(status, endsWith('ab12'));
    expect(status, isNot(contains('AIza')));
    expect(find.textContaining(_key), findsNothing, reason: 'key không hiện ở bất kỳ đâu trên màn hình');
    expect(tester.widget<TextField>(find.byKey(const ValueKey('ai_key_field'))).controller!.text, isEmpty);

    // Không có dấu vết của key trong bảng cài đặt (đi vào sao lưu) hay bảng nào khác của progress.db.
    final settings = await appSettings(tester);
    expect(settings.values.any((v) => v.contains('AIza')), isFalse);
    final dump = await db(tester, () async {
      final rows = await env.progress.customSelect("SELECT name FROM sqlite_master WHERE type='table'").get();
      final all = StringBuffer();
      for (final r in rows) {
        for (final x in await env.progress.customSelect('SELECT * FROM ${r.read<String>('name')}').get()) {
          all.write(x.data);
        }
      }
      return all.toString();
    });
    expect(dump, isNot(contains('AIza')));

    // Xoá key.
    await tapKey(tester, 'ai_key_clear');
    expect(await keys.read(), isNull);
    expect(find.text('Chưa có key'), findsOneWidget);
    await finish(tester);
  });

  testWidgets(
    'Kiểm tra kết nối: thành công và thất bại (thông báo tiếng Việt); chỉ 1 request ngắn với model đang chọn',
    (tester) async {
      keys = MemoryApiKeyStore(_key);
      await openAiSettings(tester);
      llm.enqueue([const ChatText('OK'), const ChatFinish('STOP')]);
      await tapKey(tester, 'ai_key_test');
      expect(find.text('Kết nối thành công. Sensei sẵn sàng.'), findsOneWidget);
      expect(llm.requests, hasLength(1));
      expect(llm.requests.single.model, 'gemini-3.8-flash');
      expect(llm.requests.single.maxOutputTokens, lessThanOrEqualTo(64));
      expect(llm.requests.single.turns.single.text, 'Trả lời: OK');

      llm.enqueue([const ChatError(ChatErrorCode.invalidKey)]);
      await tapKey(tester, 'ai_key_test');
      expect(find.text(chatErrorMessage(ChatErrorCode.invalidKey)), findsOneWidget);
      await finish(tester);
    },
  );

  testWidgets('chọn model: mặc định → lite → tuỳ chỉnh (kiểm tra ID) và lưu vào app_settings', (tester) async {
    await openAiSettings(tester);
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('ai_model_default'))).selected, isTrue);

    await tapKey(tester, 'ai_model_lite');
    expect((await appSettings(tester))['chat_model'], 'gemini-3.5-flash-lite');
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('ai_model_lite'))).selected, isTrue);

    await tapKey(tester, 'ai_model_custom');
    await tester.enterText(find.byKey(const ValueKey('ai_model_field')), 'a b/c');
    await tapKey(tester, 'ai_model_save');
    expect(find.textContaining('ID model chỉ gồm'), findsOneWidget);
    expect((await appSettings(tester))['chat_model'], 'gemini-3.5-flash-lite', reason: 'ID sai không được lưu');

    await tester.enterText(find.byKey(const ValueKey('ai_model_field')), 'gemini-9-pro');
    await tapKey(tester, 'ai_model_save');
    expect((await appSettings(tester))['chat_model'], 'gemini-9-pro');
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('ai_model_custom'))).selected, isTrue);

    await tapKey(tester, 'ai_model_default');
    expect((await appSettings(tester))['chat_model'], 'gemini-3.8-flash');
    await finish(tester);
  });

  testWidgets('công tắc "Gửi ngữ cảnh học" bật mặc định, tắt được và lưu', (tester) async {
    await openAiSettings(tester);
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('ai_send_context_switch'))).value, isTrue);
    await tapKey(tester, 'ai_send_context_switch');
    expect((await appSettings(tester))['chat_send_context'], '0');
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('ai_send_context_switch'))).value, isFalse);
    await finish(tester);
  });

  testWidgets('Xoá toàn bộ lịch sử chat: có xác nhận; Huỷ thì giữ nguyên', (tester) async {
    await db(tester, () async {
      final c = ProviderContainer(overrides: [appEnvProvider.overrideWithValue(appEnvFor(env))]);
      final repo = c.read(chatRepositoryProvider);
      final id = await repo.createSession(mode: ChatMode.free, title: 'x');
      await repo.addMessage(id, role: ChatRole.user, content: 'y');
      c.dispose();
    });
    await openAiSettings(tester);
    await tapKey(tester, 'ai_clear_history');
    await tester.tap(find.text('Huỷ'));
    await settle(tester);
    expect(await db(tester, () => env.progress.select(env.progress.chatSessions).get()), hasLength(1));

    await tapKey(tester, 'ai_clear_history');
    await tapKey(tester, 'ai_clear_confirm');
    expect(await db(tester, () => env.progress.select(env.progress.chatSessions).get()), isEmpty);
    expect(await db(tester, () => env.progress.select(env.progress.chatMessages).get()), isEmpty);
    expect(find.text('Đã xoá toàn bộ lịch sử chat.'), findsOneWidget);
    await finish(tester);
  });
}
