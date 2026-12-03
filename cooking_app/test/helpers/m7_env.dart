import 'dart:io';

import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/core/services/backup_file_picker.dart';
import 'package:cooking_app/core/services/journal_photo_store.dart';
import 'package:cooking_app/core/services/web_page_fetcher.dart';
import 'package:cooking_app/data/backup_providers.dart';
import 'package:cooking_app/data/import_providers.dart';
import 'package:cooking_app/data/journal_providers.dart';
import 'package:cooking_app/data/plan_providers.dart';
import 'package:cooking_app/data/providers.dart';
import 'package:cooking_app/data/skill_providers.dart';
import 'package:cooking_app/data/tip_providers.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/features/backup/backup_screen.dart';
import 'package:cooking_app/features/cooking_mode/cooking_screen.dart';
import 'package:cooking_app/features/home/home_screen.dart';
import 'package:cooking_app/features/import_recipe/import_screen.dart';
import 'package:cooking_app/features/journal/journal_detail_screen.dart';
import 'package:cooking_app/features/journal/journal_screen.dart';
import 'package:cooking_app/features/learn/skill_detail_screen.dart';
import 'package:cooking_app/features/recipes/explore_screen.dart';
import 'package:cooking_app/features/recipes/recipe_detail_screen.dart';
import 'package:cooking_app/features/settings/settings_screen.dart';
import 'package:cooking_app/features/stats/stats_screen.dart';
import 'package:cooking_app/features/tips/tip_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

class FakePageFetcher implements WebPageFetcher {
  String html = '<h1>Cá kho</h1>';
  Object? error;
  final List<Uri> urls = [];

  @override
  Future<String> fetchHtml(Uri url) async {
    urls.add(url);
    if (error != null) throw error!;
    return html;
  }
}

class FakeBackupPicker implements BackupFilePicker {
  PickedBackup? next;
  int picks = 0;

  void setText(String text, {String name = 'bepnha-backup.json'}) =>
      next = PickedBackup(
        name: name,
        sizeBytes: text.length,
        readText: () async => text,
      );

  @override
  Future<PickedBackup?> pick() async {
    picks++;
    return next;
  }
}

/// Môi trường widget test cho các màn M7: DB in-memory, AI giả, thư mục ảnh tạm.
class M7Env {
  M7Env({
    List<FakeReply>? replies,
    bool hasKey = true,
    DateTime? now,
    this.realHome = false,
  }) : adapter = FakeAdapter(replies ?? [FakeReply.text('Nhận xét thử.')]),
       keys = MemoryKeyStore(hasKey ? 'KEY-THU' : null),
       clock = FakeClock(now ?? DateTime(2026, 12, 3, 18));

  late AppDatabase db;
  late SharedPreferences prefs;
  late RecipeRepository recipes;
  late Directory photoDir;
  late GoRouter router;
  late ProviderContainer container;
  final FakeClock clock;

  /// true: dùng HomeScreen thật (chỉ nên ở giờ không có thẻ gợi ý món để tránh
  /// tràn bố cục sẵn có của thẻ nhỏ trong font test).
  final bool realHome;
  final notifications = FakeNotifications();
  final MemoryKeyStore keys;
  final FakeAdapter adapter;
  final images = FakeImageService();
  final fetcher = FakePageFetcher();
  final share = FakeShareService();
  final picker = FakeBackupPicker();

  Future<void> pump(
    WidgetTester tester, {
    String location = '/',
    Future<void> Function()? seed,
  }) async {
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      recipes = RecipeRepository(db, clock);
      await recipes.syncBuiltin([
        testRecipe(id: 'builtin-test', title: 'Thịt kho trứng'),
      ]);
      photoDir = Directory.systemTemp.createTempSync('bepnha_m7_');
      if (seed != null) await seed();
    });
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => realHome
              ? const HomeScreen()
              : const Scaffold(body: Text('TRANG CHỦ')),
        ),
        GoRoute(path: '/journal', builder: (_, _) => const JournalScreen()),
        GoRoute(
          path: '/recipes',
          builder: (_, s) => ExploreScreen(
            initialTab: ExploreScreen.tabIndexFor(s.uri.queryParameters['tab']),
          ),
        ),
        GoRoute(
          path: '/learn/:skillId',
          builder: (_, s) =>
              SkillDetailScreen(skillId: s.pathParameters['skillId'] ?? ''),
        ),
        GoRoute(
          path: '/journal/:id',
          builder: (_, s) => JournalDetailScreen(
            entryId: int.tryParse(s.pathParameters['id'] ?? '') ?? -1,
          ),
        ),
        GoRoute(path: '/import', builder: (_, _) => const ImportScreen()),
        GoRoute(path: '/backup', builder: (_, _) => const BackupScreen()),
        GoRoute(
          path: '/recipes/:id',
          builder: (_, s) => RecipeDetailScreen(
            recipeId: s.pathParameters['id'] ?? '',
            initialServings: int.tryParse(
              s.uri.queryParameters['servings'] ?? '',
            ),
          ),
        ),
        GoRoute(
          path: '/cook/:id',
          builder: (_, s) => CookingScreen(
            recipeId: s.pathParameters['id'] ?? '',
            servings: int.tryParse(s.uri.queryParameters['servings'] ?? ''),
          ),
        ),
        GoRoute(
          path: '/tips/:id',
          builder: (_, s) =>
              TipDetailScreen(tipId: s.pathParameters['id'] ?? ''),
        ),
        GoRoute(path: '/stats', builder: (_, _) => const StatsScreen()),
        GoRoute(
          path: '/settings-real',
          builder: (_, _) => const SettingsScreen(),
        ),
        GoRoute(
          path: '/settings',
          builder: (_, _) => const Scaffold(body: Text('MÀN CÀI ĐẶT')),
        ),
      ],
    );
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        wakelockServiceProvider.overrideWithValue(FakeWakelock()),
        ttsServiceProvider.overrideWithValue(FakeTts()),
        voiceCommandServiceProvider.overrideWithValue(FakeVoice()),
        timerNotificationServiceProvider.overrideWithValue(notifications),
        secureKeyStoreProvider.overrideWithValue(keys),
        geminiClientProvider.overrideWithValue(fakeGeminiClient(adapter)),
        imageServiceProvider.overrideWithValue(images),
        journalPhotoStoreProvider.overrideWithValue(
          FileJournalPhotoStore(photoDir, compress: (b) async => b),
        ),
        webPageFetcherProvider.overrideWithValue(fetcher),
        shareServiceProvider.overrideWithValue(share),
        backupFilePickerProvider.overrideWithValue(picker),
        skillAssetLoaderProvider.overrideWithValue(diskSkillLoader()),
        tipAssetLoaderProvider.overrideWithValue(diskTipLoader()),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    if (location != '/') router.push(location);
    await settle(tester);
  }

  /// sqflite ffi và I/O file chạy ở thời gian thật: chờ nhiều vòng ngắn.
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

  Future<T> run<T>(WidgetTester tester, Future<T> Function() body) async =>
      (await tester.runAsync(body)) as T;

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    await tester.runAsync(() async {
      await db.close();
      if (photoDir.existsSync()) photoDir.deleteSync(recursive: true);
    });
    container.dispose();
  }
}
