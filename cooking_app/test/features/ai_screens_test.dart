import 'dart:convert';
import 'dart:typed_data';

import 'package:cooking_app/core/ai/ai_settings.dart';
import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/data/profile_repository.dart';
import 'package:cooking_app/data/providers.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/features/profile/profile_screen.dart';
import 'package:cooking_app/features/recipes/recipe_detail_screen.dart';
import 'package:cooking_app/features/scan_ai/scan_screen.dart';
import 'package:cooking_app/features/settings/settings_screen.dart';
import 'package:cooking_app/models/family_profile.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

class _Env {
  late AppDatabase db;
  late SharedPreferences prefs;
  late RecipeRepository recipes;
  final clock = FakeClock(DateTime(2026, 12, 3, 12));
  final keys = MemoryKeyStore();
  final images = FakeImageService([
    Uint8List.fromList([1, 2, 3]),
  ]);
  late FakeAdapter adapter;
  late ProviderContainer container;
  late GoRouter router;

  Future<void> pump(
    WidgetTester tester, {
    required String initial,
    List<FakeReply> replies = const [],
    Map<String, Object> prefsValues = const {},
  }) async {
    adapter = FakeAdapter(replies.isEmpty ? [FakeReply.text('{}')] : replies);
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues(prefsValues);
      prefs = await SharedPreferences.getInstance();
      db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      recipes = RecipeRepository(db, clock);
    });
    router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(path: '/scan', builder: (_, _) => const ScanScreen()),
        GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
        GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
        GoRoute(
          path: '/recipes/:id',
          builder: (_, s) => RecipeDetailScreen(
            recipeId: s.pathParameters['id'] ?? '',
            initialServings: int.tryParse(
              s.uri.queryParameters['servings'] ?? '',
            ),
          ),
        ),
      ],
    );
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        secureKeyStoreProvider.overrideWithValue(keys),
        imageServiceProvider.overrideWithValue(images),
        geminiClientProvider.overrideWithValue(fakeGeminiClient(adapter)),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await settle(tester);
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
    // sqflite ffi chạy thời gian thật: chờ nhiều vòng để không flaky khi máy tải nặng.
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
    await tester.runAsync(() => db.close());
    container.dispose();
  }
}

String _scan() => jsonEncode({
  'ingredients': ['Trứng', 'Cà chua'],
  'suggestions': [
    {
      'name': 'Trứng xào cà',
      'reason': 'Nhanh gọn',
      'totalMinutes': 15,
      'difficulty': 'easy',
    },
  ],
});

void main() {
  sqfliteFfiInit();

  testWidgets('Quét AI chưa có key: hướng dẫn + nút Nhập API Key', (t) async {
    final env = _Env();
    await env.pump(t, initial: '/scan');
    expect(
      find.text('Cần Gemini API Key để dùng tính năng AI'),
      findsOneWidget,
    );
    await t.tap(find.text('Nhập API Key'));
    await env.settle(t);
    expect(find.text('Cài đặt AI'), findsWidgets);
    expect(env.adapter.requests, isEmpty);
    await env.dispose(t);
  });

  testWidgets(
    'Quét AI: ảnh -> chips -> Gợi ý lại không gửi ảnh -> nháp -> Lưu thành ai_saved',
    (t) async {
      final env = _Env()..keys.value = 'KEY';
      await env.pump(
        t,
        initial: '/scan',
        replies: [
          FakeReply.text(_scan()),
          FakeReply.text(_scan()),
          FakeReply.text(jsonEncode(recipeJson(title: 'Trứng xào cà'))),
        ],
      );
      await t.tap(find.text('Chụp ảnh'));
      await env.settle(t);
      expect(find.text('Trứng'), findsOneWidget); // chip
      expect(find.text('Cà chua'), findsOneWidget);
      expect(find.text('Trứng xào cà'), findsOneWidget);
      expect(jsonEncode(env.adapter.bodies[0]), contains('inline_data'));

      // Xoá một chip rồi "Gợi ý lại": không gửi lại ảnh.
      await t.tap(
        find.descendant(
          of: find.widgetWithText(InputChip, 'Cà chua'),
          matching: find.byTooltip('Delete'),
        ),
      );
      await t.pump();
      await t.tap(find.text('Gợi ý lại'));
      await env.settle(t);
      expect(env.adapter.requests, hasLength(2));
      final second = jsonEncode(env.adapter.bodies[1]);
      expect(second, isNot(contains('inline_data')));

      await t.tap(find.text('Trứng xào cà'));
      await env.settle(t);
      expect(
        find.text('Bản nháp do AI soạn - chưa lưu vào Sổ tay món nhà.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.favorite_border), findsNothing);
      expect(find.text('Lưu'), findsOneWidget);

      await t.tap(find.text('Lưu'));
      await env.settle(t);
      final saved = await t.runAsync(
        () =>
            env.recipes.query(const RecipeQuery(source: RecipeSource.aiSaved)),
      );
      expect(saved, hasLength(1));
      expect(saved!.single.id, startsWith('ai-'));
      await env.settle(t);
      // Đã chuyển sang món đã lưu: có nút yêu thích, không còn nút Lưu.
      expect(find.byIcon(Icons.favorite_border), findsOneWidget);
      await env.dispose(t);
    },
  );

  testWidgets(
    'Quét AI: lỗi mạng hiện thông điệp tiếng Việt, chips còn nguyên',
    (t) async {
      final env = _Env()..keys.value = 'KEY';
      await env.pump(t, initial: '/scan', replies: [const FakeReply.network()]);
      await t.enterText(find.byType(TextField), 'trứng');
      await t.tap(find.byIcon(Icons.add).first);
      await t.pump();
      await t.tap(find.text('Gợi ý món'));
      await env.settle(t);
      expect(find.textContaining('Không có kết nối mạng'), findsOneWidget);
      expect(find.text('trứng'), findsOneWidget);
      await env.dispose(t);
    },
  );

  testWidgets('Chi tiết bản nháp: banner dị ứng + số người mặc định từ hồ sơ', (
    t,
  ) async {
    final env = _Env();
    await env.pump(
      t,
      initial: '/recipes/draft-1',
      prefsValues: {
        ProfileRepository.prefsKey: jsonEncode(
          const FamilyProfile(
            defaultServings: 6,
            allergies: ['trung'],
          ).toJson(),
        ),
      },
    );
    // Chưa có bản nháp trong provider -> màn "không tìm thấy", không trắng.
    expect(find.text('Không tìm thấy món này.'), findsOneWidget);
    env.container
        .read(draftRecipesProvider.notifier)
        .put(testRecipe(id: 'draft-1', overrides: {'source': 'ai_saved'}));
    await env.settle(t);
    expect(find.textContaining('Cảnh báo'), findsOneWidget);
    expect(find.textContaining('Trứng vịt'), findsWidgets);
    expect(find.text('6'), findsOneWidget); // servings mặc định theo hồ sơ
    await env.dispose(t);
  });

  testWidgets('Cài đặt AI: lưu key, kiểm tra key, đổi model, xoá key', (
    t,
  ) async {
    final env = _Env();
    await env.pump(
      t,
      initial: '/settings',
      replies: [
        FakeReply(
          200,
          jsonEncode({
            'models': [
              {
                'name': 'models/gemini-new',
                'supportedGenerationMethods': ['generateContent'],
              },
            ],
          }),
        ),
      ],
    );
    expect(find.text('Xoá key'), findsNothing);
    await t.enterText(find.byType(TextField), 'MY-SECRET');
    await t.tap(find.text('Lưu key'));
    await env.settle(t);
    expect(env.keys.value, 'MY-SECRET');
    expect(
      env.prefs.getKeys().any(
        (k) => (env.prefs.get(k)).toString().contains('MY-SECRET'),
      ),
      isFalse,
    );
    expect(find.text('Xoá key'), findsOneWidget);

    await t.tap(find.text('Kiểm tra key'));
    await env.settle(t);
    expect(find.textContaining('Key hợp lệ'), findsOneWidget);
    expect(env.adapter.requests.single.headers['x-goog-api-key'], 'MY-SECRET');

    await t.tap(find.byType(DropdownButtonFormField<String>));
    await env.settle(t);
    await t.tap(find.text('gemini-new').last);
    await env.settle(t);
    expect(env.container.read(aiSettingsProvider).model, 'gemini-new');
    expect(AiSettingsStore(env.prefs).load().model, 'gemini-new');

    await t.tap(find.text('Xoá key'));
    await env.settle(t);
    await t.tap(find.text('Xoá'));
    await env.settle(t);
    expect(env.keys.value, isNull);
    await env.dispose(t);
  });

  testWidgets('Cài đặt AI: key sai -> thông báo lỗi tiếng Việt', (t) async {
    final env = _Env()..keys.value = 'BAD';
    await env.pump(
      t,
      initial: '/settings',
      replies: [const FakeReply(403, '{}')],
    );
    await t.tap(find.text('Kiểm tra key'));
    await env.settle(t);
    expect(find.textContaining('không hợp lệ'), findsOneWidget);
    await env.dispose(t);
  });

  testWidgets('Hồ sơ: thêm dị ứng, đổi số người, lưu và đọc lại', (t) async {
    final env = _Env();
    await env.pump(t, initial: '/profile');
    await t.enterText(
      find.widgetWithText(TextField, 'Ví dụ: tôm, đậu phộng'),
      'tôm',
    );
    await t.tap(find.byTooltip('Thêm').first);
    await t.pump();
    await t.tap(find.byTooltip('Tăng'));
    await t.pump();
    await t.drag(find.byType(ListView), const Offset(0, -600));
    await t.pump();
    await t.tap(find.text('Lưu hồ sơ'));
    await env.settle(t);
    final saved = ProfileRepository(env.prefs).load();
    expect(saved.allergies, ['tôm']);
    expect(saved.defaultServings, 5);
    await env.dispose(t);
  });
}
