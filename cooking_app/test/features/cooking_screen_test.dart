import 'dart:convert';

import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/core/services/tts_service.dart';
import 'package:cooking_app/core/services/voice_command_service.dart';
import 'package:cooking_app/data/providers.dart';
import 'package:cooking_app/data/skill_providers.dart';
import 'package:cooking_app/models/recipe.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/data/seed_loader.dart';
import 'package:cooking_app/features/cooking_mode/cooking_screen.dart';
import 'package:cooking_app/features/cooking_mode/timer_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

Map<String, Object?> _step(int order, String title, int seconds) => {
  'order': order,
  'title': title,
  'instruction': 'Làm $title cẩn thận.',
  'tip': null,
  'durationSeconds': seconds,
};

class _Env {
  late AppDatabase db;
  late SharedPreferences prefs;
  late RecipeRepository recipes;
  final clock = FakeClock(DateTime(2026, 12, 3, 18));
  final wakelock = FakeWakelock();
  final tts = FakeTts();
  final voice = FakeVoice();
  final notifications = FakeNotifications();
  final keys = MemoryKeyStore();
  final adapter = FakeAdapter([FakeReply.text('Thêm chút đường.')]);
  late GoRouter router;
  late ProviderContainer container;

  Future<void> pump(
    WidgetTester tester, {
    String location = '/cook/builtin-test?servings=4',
    Recipe? draft,
  }) async {
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      recipes = RecipeRepository(db, clock);
      final seed = jsonEncode({
        'seedVersion': 1,
        'recipes': [
          recipeJson(
            overrides: {
              'steps': [
                _step(1, 'Sơ chế', 0),
                _step(2, 'Luộc', 600),
                _step(3, 'Bày ra đĩa', 0),
              ],
            },
          ),
        ],
      });
      await SeedLoader(
        repository: recipes,
        prefs: prefs,
        loadAsset: () async => seed,
      ).run();
    });
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('TRANG CHỦ')),
        ),
        GoRoute(
          path: '/cook/:id',
          builder: (_, s) => CookingScreen(
            recipeId: s.pathParameters['id'] ?? '',
            servings: int.tryParse(s.uri.queryParameters['servings'] ?? ''),
          ),
        ),
      ],
    );
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        wakelockServiceProvider.overrideWithValue(wakelock),
        ttsServiceProvider.overrideWithValue(tts),
        voiceCommandServiceProvider.overrideWithValue(voice),
        timerNotificationServiceProvider.overrideWithValue(notifications),
        secureKeyStoreProvider.overrideWithValue(keys),
        geminiClientProvider.overrideWithValue(fakeGeminiClient(adapter)),
        skillAssetLoaderProvider.overrideWithValue(diskSkillLoader()),
      ],
    );
    if (draft != null) container.read(draftRecipesProvider.notifier).put(draft);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    // Mở màn nấu bằng push để có thể pop về Trang chủ.
    router.push(location);
    await settle(tester);
  }

  /// sqflite ffi chạy ở isolate khác (thời gian thật): chờ nhiều vòng ngắn
  /// thay vì 1 lần 150ms để không fail khi máy đang tải nặng.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // Cho các Future.delayed của rung (500ms x 3) chạy hết.
    await tester.pump(const Duration(seconds: 3));
    await tester.runAsync(() => db.close());
    container.dispose();
  }
}

void main() {
  sqfliteFfiInit();

  testWidgets(
    'vào màn: bật wakelock, hiện bước 1; thoát: tắt wakelock/TTS/mic',
    (tester) async {
      final env = _Env();
      await env.pump(tester);
      expect(env.wakelock.enabled, isTrue);
      expect(find.text('Bước 1/3'), findsOneWidget);
      expect(find.text('Làm Sơ chế cẩn thận.'), findsOneWidget);
      expect(find.text('Nguyên liệu (4 người)'), findsOneWidget);

      env.router.pop();
      await env.settle(tester);
      expect(env.wakelock.enabled, isFalse);
      expect(env.tts.stopCount, greaterThan(0));
      expect(env.voice.stopCount, greaterThan(0));
      await env.dispose(tester);
    },
  );

  testWidgets(
    'nút Trước/Sau cao >= 64dp, chữ hướng dẫn >= 24sp, lưu phiên khi đổi bước',
    (tester) async {
      final env = _Env();
      await env.pump(tester);

      expect(
        tester.getSize(find.widgetWithText(FilledButton, 'Sau')).height,
        greaterThanOrEqualTo(64),
      );
      expect(
        tester.getSize(find.widgetWithText(OutlinedButton, 'Trước')).height,
        greaterThanOrEqualTo(64),
      );
      final text = tester.widget<Text>(find.text('Làm Sơ chế cẩn thận.'));
      expect(text.style!.fontSize, greaterThanOrEqualTo(24));

      // Bước 1: nút Trước bị khoá.
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Trước'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Sau'));
      await env.settle(tester);
      expect(find.text('Bước 2/3'), findsOneWidget);
      expect(
        env.container.read(cookingSessionRepositoryProvider).load()!.stepIndex,
        1,
      );

      await tester.tap(find.text('Sau'));
      await env.settle(tester);
      expect(find.text('Hoàn thành'), findsOneWidget);
      expect(
        env.container.read(cookingSessionRepositoryProvider).load()!.stepIndex,
        2,
      );

      await tester.tap(find.text('Trước'));
      await env.settle(tester);
      expect(
        env.container.read(cookingSessionRepositoryProvider).load()!.stepIndex,
        1,
      );
      await env.dispose(tester);
    },
  );

  testWidgets('Hoàn thành: ghi cooking_logs, xoá phiên, về màn trước', (
    tester,
  ) async {
    final env = _Env();
    await env.pump(tester);
    await tester.tap(find.text('Sau'));
    await env.settle(tester);
    await tester.tap(find.text('Sau'));
    await env.settle(tester);
    await tester.tap(find.text('Hoàn thành'));
    await env.settle(tester);
    // Món đã lưu: hiện sheet nhật ký (tuỳ chọn), bỏ qua được.
    expect(find.text('Ghi nhật ký bếp'), findsOneWidget);
    await tester.tap(find.text('Bỏ qua'));
    await env.settle(tester);

    expect(find.text('TRANG CHỦ'), findsOneWidget);
    expect(env.container.read(cookingSessionRepositoryProvider).load(), isNull);
    final count = await tester.runAsync(
      () => env.recipes.cookedCount('builtin-test'),
    );
    expect(count, 1);
    await env.dispose(tester);
  });

  testWidgets('bản nháp AI: nấu xong chọn Lưu -> ai_saved + ghi log id mới', (
    tester,
  ) async {
    final env = _Env();
    final draft = testRecipe(
      id: 'draft-abc',
      overrides: {'source': 'ai_saved'},
    );
    await env.pump(
      tester,
      location: '/cook/draft-abc?servings=4',
      draft: draft,
    );
    expect(find.text('Bước 1/1'), findsOneWidget);
    // Bản nháp không lưu phiên nấu (không thể tiếp tục sau khi mở lại app).
    expect(env.container.read(cookingSessionRepositoryProvider).load(), isNull);
    await tester.tap(find.text('Hoàn thành'));
    await env.settle(tester);
    expect(find.text('Lưu vào Sổ tay món nhà?'), findsOneWidget);
    await tester.tap(find.text('Lưu'));
    await env.settle(tester);
    // Sau khi chọn Lưu mới tới sheet nhật ký.
    expect(find.text('Ghi nhật ký bếp'), findsOneWidget);
    await tester.tap(find.text('Bỏ qua'));
    await env.settle(tester);

    expect(find.text('TRANG CHỦ'), findsOneWidget);
    final saved = await tester.runAsync(
      () => env.recipes.query(const RecipeQuery(source: RecipeSource.aiSaved)),
    );
    expect(saved, hasLength(1));
    expect(saved!.single.id, startsWith('ai-'));
    final logs = await tester.runAsync(
      () => env.recipes.cookedCount(saved.single.id),
    );
    expect(logs, 1);
    await env.dispose(tester);
  });

  testWidgets('bản nháp AI: chọn Không lưu -> không lưu, không ghi log', (
    tester,
  ) async {
    final env = _Env();
    final draft = testRecipe(id: 'draft-abc');
    await env.pump(
      tester,
      location: '/cook/draft-abc?servings=4',
      draft: draft,
    );
    await tester.tap(find.text('Hoàn thành'));
    await env.settle(tester);
    await tester.tap(find.text('Không lưu'));
    await env.settle(tester);

    expect(find.text('TRANG CHỦ'), findsOneWidget);
    final saved = await tester.runAsync(
      () => env.recipes.query(const RecipeQuery(source: RecipeSource.aiSaved)),
    );
    expect(saved, isEmpty);
    final logs = await tester.runAsync(
      () => env.recipes.cookedCount('draft-abc'),
    );
    expect(logs, 0);
    await env.dispose(tester);
  });

  testWidgets(
    'servings khác base: nhắc lượng tính cho base và bottom sheet đã quy đổi',
    (tester) async {
      final env = _Env();
      await env.pump(tester, location: '/cook/builtin-test?servings=6');
      expect(find.textContaining('tính cho 4 người'), findsOneWidget);
      expect(find.text('Nguyên liệu (6 người)'), findsOneWidget);

      await tester.tap(find.text('Nguyên liệu (6 người)'));
      await env.settle(tester);
      expect(find.text('6 quả'), findsOneWidget); // 4 quả x 6/4
      expect(find.text('vừa đủ'), findsOneWidget);
      await env.dispose(tester);
    },
  );

  testWidgets('servings = base: không hiện dòng nhắc', (tester) async {
    final env = _Env();
    await env.pump(tester);
    expect(find.textContaining('tính cho'), findsNothing);
    await env.dispose(tester);
  });

  testWidgets(
    'hẹn giờ: đặt thông báo, hiện mini-timer, hết giờ hiện dialog, tắt thì huỷ',
    (tester) async {
      final env = _Env();
      await env.pump(tester);
      await tester.tap(find.text('Sau'));
      await env.settle(tester);

      await tester.tap(find.text('Hẹn giờ 10 phút'));
      await env.settle(tester);
      expect(env.notifications.permissionRequests, 1);
      expect(env.notifications.scheduled, hasLength(1));
      expect(
        env.notifications.scheduled.values.single.atMs,
        env.clock.nowMs() + 600000,
      );
      expect(find.textContaining('Luộc · 10:00'), findsOneWidget);

      env.clock.advance(const Duration(minutes: 4));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Luộc · 06:00'), findsOneWidget);

      env.clock.advance(const Duration(minutes: 6));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Hết giờ!'), findsOneWidget);

      await tester.tap(find.text('Tắt'));
      await tester.pump(const Duration(seconds: 3));
      await env.settle(tester);
      expect(env.container.read(timerControllerProvider), isEmpty);
      expect(env.notifications.scheduled, isEmpty);
      await env.dispose(tester);
    },
  );

  testWidgets('hết giờ rồi bấm +1 phút: dời giờ, không còn dialog', (
    tester,
  ) async {
    final env = _Env();
    await env.pump(tester);
    await tester.tap(find.text('Sau'));
    await env.settle(tester);
    await tester.tap(find.text('Hẹn giờ 10 phút'));
    await env.settle(tester);

    env.clock.advance(const Duration(minutes: 10, seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('+1 phút'));
    await tester.pump(const Duration(seconds: 3));
    await env.settle(tester);
    expect(find.text('Hết giờ!'), findsNothing);
    final t = env.container.read(timerControllerProvider).single;
    expect(t.remainingSeconds(env.clock.nowMs()), greaterThan(0));
    await env.dispose(tester);
  });

  testWidgets('đủ 5 timer thì báo giới hạn', (tester) async {
    final env = _Env();
    await env.pump(tester);
    final controller = env.container.read(timerControllerProvider.notifier);
    for (var i = 0; i < 5; i++) {
      await controller.start(
        recipeId: 'builtin-test',
        label: 'x$i',
        stepOrder: 1,
        durationSeconds: 600,
      );
    }
    await tester.tap(find.text('Sau'));
    await env.settle(tester);
    await tester.tap(find.text('Hẹn giờ 10 phút'));
    await env.settle(tester);
    expect(find.textContaining('Tối đa 5 hẹn giờ'), findsOneWidget);
    expect(env.container.read(timerControllerProvider), hasLength(5));
    await env.dispose(tester);
  });

  group('giọng nói', () {
    testWidgets('lệnh "tiếp theo" chuyển bước; dừng TTS trước khi nghe', (
      tester,
    ) async {
      final env = _Env();
      await env.pump(tester);
      env.voice.next = const VoiceListenResult.text('tiếp theo');
      final stopsBefore = env.tts.stopCount;
      await tester.tap(find.byIcon(Icons.mic));
      await env.settle(tester);
      expect(env.tts.stopCount, greaterThan(stopsBefore));
      expect(env.voice.listenCount, 1);
      expect(find.text('Bước 2/3'), findsOneWidget);
      await env.dispose(tester);
    });

    testWidgets('lệnh "hẹn giờ năm phút" tạo timer 5 phút', (tester) async {
      final env = _Env();
      await env.pump(tester);
      env.voice.next = const VoiceListenResult.text('hẹn giờ năm phút');
      await tester.tap(find.byIcon(Icons.mic));
      await env.settle(tester);
      final t = env.container.read(timerControllerProvider).single;
      expect(t.durationSeconds, 300);
      await env.dispose(tester);
    });

    testWidgets('câu hỏi tự do, chưa có key -> SOS hướng dẫn nhập key', (
      tester,
    ) async {
      final env = _Env();
      await env.pump(tester);
      env.voice.next = const VoiceListenResult.text('thịt bị mặn thì sao');
      await tester.tap(find.byIcon(Icons.mic));
      await env.settle(tester);
      expect(find.text('Cần API Key để hỏi AI Chef'), findsOneWidget);
      expect(find.text('Nhập API Key'), findsOneWidget);
      expect(env.adapter.requests, isEmpty);
      await env.dispose(tester);
    });

    testWidgets(
      'câu hỏi tự do, có key -> gửi AI kèm ngữ cảnh bước, hiện câu trả lời',
      (tester) async {
        final env = _Env();
        env.keys.value = 'KEY-TEST';
        await env.pump(tester);
        env.voice.next = const VoiceListenResult.text('thịt bị mặn thì sao');
        await tester.tap(find.byIcon(Icons.mic));
        await env.settle(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Thêm chút đường.'), findsOneWidget);
        final prompt = env.adapter.bodies.single.toString();
        expect(prompt, contains('thịt bị mặn thì sao'));
        expect(prompt, contains('Thịt kho trứng'));
        expect(prompt, contains('Đang ở bước 1/3'));
        expect(
          env.adapter.requests.single.headers['x-goog-api-key'],
          'KEY-TEST',
        );
        await env.dispose(tester);
      },
    );

    testWidgets(
      'không có quyền / không khả dụng / không nghe rõ -> báo tiếng Việt',
      (tester) async {
        final env = _Env();
        await env.pump(tester);
        env.voice.next = const VoiceListenResult.error(VoiceError.noPermission);
        await tester.tap(find.byIcon(Icons.mic));
        await env.settle(tester);
        expect(find.textContaining('quyền micro'), findsOneWidget);

        env.voice.next = const VoiceListenResult.error(VoiceError.unavailable);
        await tester.tap(find.byIcon(Icons.mic));
        await env.settle(tester);
        expect(
          find.textContaining('không hỗ trợ nhận giọng nói'),
          findsOneWidget,
        );
        expect(
          find.text('Bước 1/3'),
          findsOneWidget,
        ); // app vẫn dùng bình thường
        await env.dispose(tester);
      },
    );
  });

  group('TTS', () {
    testWidgets('bật Tự đọc: đọc bước hiện tại và đọc lại khi đổi bước', (
      tester,
    ) async {
      final env = _Env();
      await env.pump(tester);
      await tester.tap(find.byType(Switch));
      await env.settle(tester);
      expect(env.tts.spoken.single, contains('Làm Sơ chế cẩn thận.'));
      await tester.tap(find.text('Sau'));
      await env.settle(tester);
      expect(env.tts.spoken, hasLength(2));
      expect(env.tts.spoken.last, contains('Luộc'));
      await env.dispose(tester);
    });

    testWidgets(
      'máy không có giọng Việt: báo, công tắc không bật, không crash',
      (tester) async {
        final env = _Env();
        env.tts.availability = TtsAvailability.noVietnameseVoice;
        await env.pump(tester);
        await tester.tap(find.byType(Switch));
        await env.settle(tester);
        expect(find.textContaining('giọng đọc tiếng Việt'), findsOneWidget);
        expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
        expect(env.tts.spoken, isEmpty);
        await env.dispose(tester);
      },
    );
  });

  testWidgets('không tìm thấy món -> thông báo, không màn trắng', (
    tester,
  ) async {
    final env = _Env();
    await env.pump(tester, location: '/cook/khong-co');
    expect(find.text('Không tìm thấy món này.'), findsOneWidget);
    await env.dispose(tester);
  });
}
