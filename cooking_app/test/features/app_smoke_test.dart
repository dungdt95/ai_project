import 'dart:convert';

import 'package:cooking_app/app.dart';
import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/data/providers.dart';
import 'package:cooking_app/data/skill_providers.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/data/seed_loader.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('Home -> Khám phá -> Chi tiết: đổi số người đổi định lượng', (
    tester,
  ) async {
    late AppDatabase db;
    late SharedPreferences prefs;
    final clock = FakeClock(DateTime(2026, 12, 3, 7));

    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final seed = jsonEncode({
        'seedVersion': 1,
        'recipes': [recipeJson(id: 'builtin-test', title: 'Thịt kho trứng')],
      });
      await SeedLoader(
        repository: RecipeRepository(db, clock),
        prefs: prefs,
        loadAsset: () async => seed,
      ).run();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          wakelockServiceProvider.overrideWithValue(FakeWakelock()),
          ttsServiceProvider.overrideWithValue(FakeTts()),
          voiceCommandServiceProvider.overrideWithValue(FakeVoice()),
          timerNotificationServiceProvider.overrideWithValue(
            FakeNotifications(),
          ),
          skillAssetLoaderProvider.overrideWithValue(diskSkillLoader()),
        ],
        child: const BepNhaApp(),
      ),
    );
    Future<void> settle() async {
      await tester.pump(const Duration(milliseconds: 300));
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 300));
    }

    await settle();
    expect(find.text('Hôm nay nấu gì cho bữa sáng?'), findsOneWidget);

    await tester.tap(find.text('Khám phá'));
    await settle();
    expect(find.text('Thịt kho trứng'), findsOneWidget);

    await tester.tap(find.text('Thịt kho trứng'));
    await settle();
    expect(find.text('4 quả'), findsOneWidget);
    await tester.tap(find.byTooltip('Tăng'));
    await tester.pump();
    await tester.tap(find.byTooltip('Tăng'));
    await tester.pump();
    expect(find.text('6 quả'), findsOneWidget);
    expect(find.text('vừa đủ'), findsOneWidget);

    await tester.tap(find.text('Bắt đầu nấu'));
    await settle();
    expect(find.text('Bước 1/1'), findsOneWidget);
    expect(find.text('Hoàn thành'), findsOneWidget);

    await tester.runAsync(() => db.close());
  });
}
