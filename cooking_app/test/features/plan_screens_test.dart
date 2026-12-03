import 'dart:convert';

import 'package:cooking_app/app.dart';
import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/data/meal_plan_repository.dart';
import 'package:cooking_app/data/plan_providers.dart';
import 'package:cooking_app/data/providers.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/data/seed_loader.dart';
import 'package:cooking_app/data/share_service.dart';
import 'package:cooking_app/data/shopping_repository.dart';
import 'package:cooking_app/core/utils/meal_time.dart';
import 'package:cooking_app/models/meal_plan_entry.dart';
import 'package:cooking_app/models/shopping_item.dart';
import 'package:cooking_app/core/utils/grocery_category.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

class FakeShare implements ShareService {
  final List<String> texts = [];

  @override
  Future<void> shareText(String text, {String? subject}) async =>
      texts.add(text);

  @override
  Future<void> shareTextFile(
    String fileName,
    String content, {
    String? subject,
  }) async {}
}

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late FakeShare share;
  late FakeAdapter adapter;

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

  Future<void> pumpApp(
    WidgetTester tester, {
    int recipeCount = 1,
    String? key = 'k',
    List<FakeReply> replies = const [],
  }) async {
    final clock = FakeClock(DateTime(2026, 12, 3, 7)); // Thứ 5
    tester.view.physicalSize = const Size(800, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late SharedPreferences prefs;
    share = FakeShare();
    adapter = FakeAdapter(replies.isEmpty ? [FakeReply.text('{}')] : replies);
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final seed = jsonEncode({
        'seedVersion': 1,
        'recipes': [
          for (var i = 1; i <= recipeCount; i++)
            recipeJson(
              id: 'builtin-$i',
              title: i == 1 ? 'Thịt kho trứng' : 'Món số $i',
            ),
        ],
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
          secureKeyStoreProvider.overrideWithValue(MemoryKeyStore(key)),
          geminiClientProvider.overrideWithValue(fakeGeminiClient(adapter)),
          wakelockServiceProvider.overrideWithValue(FakeWakelock()),
          ttsServiceProvider.overrideWithValue(FakeTts()),
          voiceCommandServiceProvider.overrideWithValue(FakeVoice()),
          timerNotificationServiceProvider.overrideWithValue(
            FakeNotifications(),
          ),
          shareServiceProvider.overrideWithValue(share),
        ],
        child: const BepNhaApp(),
      ),
    );
    await settle(tester);
  }

  Future<void> openPlanTab(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Thực đơn'),
      ),
    );
    await settle(tester);
  }

  testWidgets('tuần T2→CN, đổi tuần, thêm món từ thư viện, đổi số người, xoá', (
    tester,
  ) async {
    await pumpApp(tester);
    await openPlanTab(tester);
    expect(find.text('Tuần 30/11 - 6/12'), findsOneWidget);
    expect(find.text('Thứ 5 3/12 (hôm nay)'), findsOneWidget);
    expect(find.text('Chưa có món'), findsWidgets);

    // Thêm món vào bữa trưa Thứ 5 (hôm nay) từ thư viện.
    await tester.ensureVisible(find.byTooltip('Thêm món bữa trưa Thứ 5'));
    await tester.tap(find.byTooltip('Thêm món bữa trưa Thứ 5'));
    await settle(tester);
    await tester.tap(find.text('Thịt kho trứng'));
    await settle(tester);
    expect(find.text('Thịt kho trứng'), findsOneWidget);
    // Số người mặc định = hồ sơ gia đình (4).
    final repo = MealPlanRepository(db);
    var saved = await tester.runAsync(
      () => repo.listRange('2026-11-30', '2026-12-06'),
    );
    expect(saved!.single.date, '2026-12-03');
    expect(saved.single.meal.code, 'lunch');
    expect(saved.single.servings, 4);

    // Đổi số người qua menu.
    await tester.tap(find.byTooltip('Số người: 4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6 người'));
    await settle(tester);
    saved = await tester.runAsync(
      () => repo.listRange('2026-11-30', '2026-12-06'),
    );
    expect(saved!.single.servings, 6);

    // Đổi tuần: sang tuần sau không thấy món; quay lại bằng nút tuần trước.
    await tester.tap(find.byTooltip('Tuần sau'));
    await settle(tester);
    expect(find.text('Tuần 7/12 - 13/12'), findsOneWidget);
    expect(find.text('Thịt kho trứng'), findsNothing);
    await tester.tap(find.byTooltip('Tuần trước'));
    await settle(tester);
    expect(find.text('Thịt kho trứng'), findsOneWidget);

    // Xoá.
    await tester.tap(find.byTooltip('Xoá khỏi thực đơn').first);
    await settle(tester);
    expect(find.text('Thịt kho trứng'), findsNothing);
    await tester.runAsync(() => db.close());
  });

  testWidgets('món đã bị xoá khỏi thư viện hiển thị an toàn', (tester) async {
    await pumpApp(tester);
    await tester.runAsync(() async {
      await MealPlanRepository(db).applyPicks(
        picks: const [],
        from: '2026-12-03',
        to: '2026-12-03',
        meals: {},
        overwrite: false,
        servings: 4,
        nowMs: 0,
      );
      await db.db.insert('meal_plan_entries', {
        'id': 'x',
        'date': '2026-12-04',
        'meal': 'dinner',
        'recipe_id': 'builtin-da-xoa',
        'servings': 3,
        'created_at_ms': 0,
      });
    });
    await openPlanTab(tester);
    expect(find.text('Món không còn trong thư viện'), findsOneWidget);
    await tester.runAsync(() => db.close());
  });

  testWidgets('Chi tiết món: "Thêm vào thực đơn" ghi đúng ngày + bữa', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Khám phá'),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Thịt kho trứng'));
    await settle(tester);
    await tester.tap(find.byTooltip('Thêm vào thực đơn'));
    await settle(tester);
    expect(find.text('Thêm vào thực đơn'), findsOneWidget); // tiêu đề sheet
    await tester.tap(find.textContaining('Thứ 6 4/12'));
    await tester.pump();
    await tester.tap(find.text('Tối'));
    await tester.pump();
    await tester.tap(find.text('Thêm'));
    await settle(tester);
    expect(find.text('Đã thêm vào thực đơn'), findsOneWidget);
    final saved = await tester.runAsync(
      () => MealPlanRepository(db).listRange('2026-12-01', '2026-12-31'),
    );
    expect(saved!.single.date, '2026-12-04');
    expect(saved.single.meal.code, 'dinner');
    expect(saved.single.recipeId, 'builtin-1');
    await tester.runAsync(() => db.close());
  });

  testWidgets('Đi chợ: tick, thêm tay, chia sẻ văn bản, xoá hết cần xác nhận', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.runAsync(() async {
      final repo = ShoppingRepository(db);
      await repo.insert(
        const ShoppingItem(
          id: '1',
          name: 'Thịt gà',
          nameKey: 'thit ga',
          quantity: 500,
          unit: 'g',
          category: GroceryCategory.thitCa,
          source: ShoppingSource.plan,
          createdAtMs: 1,
        ),
      );
      await repo.insert(
        const ShoppingItem(
          id: '2',
          name: 'Cà chua',
          nameKey: 'ca chua',
          quantity: 3,
          unit: 'quả',
          category: GroceryCategory.rauCu,
          source: ShoppingSource.plan,
          createdAtMs: 2,
        ),
      );
    });
    await openPlanTab(tester);
    await tester.tap(find.text('Đi chợ'));
    await settle(tester);
    expect(find.text('Thịt gà'), findsOneWidget);
    expect(find.text('500 g'), findsOneWidget);

    // Thêm tay.
    await tester.enterText(find.byType(TextField).first, 'Bột giặt');
    await tester.tap(find.byTooltip('Thêm dòng'));
    await settle(tester);
    expect(find.text('Bột giặt'), findsOneWidget);

    // Tick Cà chua rồi chia sẻ: dòng đã tick không có trong văn bản.
    await tester.tap(find.text('Cà chua'));
    await settle(tester);
    await tester.tap(find.byTooltip('Chia sẻ danh sách'));
    await settle(tester);
    expect(share.texts.length, 1);
    expect(share.texts.single, contains('☐ Thịt gà - 500 g'));
    expect(share.texts.single, contains('☐ Bột giặt - vừa đủ'));
    expect(share.texts.single, isNot(contains('Cà chua')));

    // Xoá hết: có hộp thoại xác nhận, huỷ thì không mất gì.
    await tester.tap(find.byTooltip('Thêm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá hết danh sách'));
    await tester.pumpAndSettle();
    expect(find.text('Xoá hết danh sách?'), findsOneWidget);
    await tester.tap(find.text('Huỷ'));
    await settle(tester);
    expect(find.text('Thịt gà'), findsOneWidget);

    await tester.tap(find.byTooltip('Thêm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá hết danh sách'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá hết'));
    await settle(tester);
    expect(find.text('Thịt gà'), findsNothing);
    expect(find.textContaining('Danh sách đi chợ trống'), findsOneWidget);
    await tester.runAsync(() => db.close());
  });

  testWidgets('Đã mua xong: thêm vào tủ lạnh rồi xoá khỏi danh sách', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.runAsync(
      () => ShoppingRepository(db).insert(
        const ShoppingItem(
          id: '1',
          name: 'Cà chua',
          nameKey: 'ca chua',
          quantity: 3,
          unit: 'quả',
          category: GroceryCategory.rauCu,
          checked: true,
          source: ShoppingSource.plan,
          createdAtMs: 1,
        ),
      ),
    );
    await openPlanTab(tester);
    await tester.tap(find.text('Đi chợ'));
    await settle(tester);
    await tester.tap(find.byTooltip('Đã mua xong'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm vào tủ lạnh'));
    await settle(tester);
    expect(find.textContaining('Đã thêm 1 món vào tủ lạnh'), findsOneWidget);
    expect(find.text('Cà chua'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Tủ lạnh'),
      ),
    );
    await settle(tester);
    expect(find.text('Cà chua'), findsOneWidget);
    await tester.runAsync(() => db.close());
  });

  testWidgets('AI xếp thực đơn: chưa có key → hướng dẫn nhập key', (
    tester,
  ) async {
    await pumpApp(tester, key: null);
    await openPlanTab(tester);
    await tester.tap(find.text('AI xếp thực đơn'));
    await settle(tester);
    await tester.tap(find.text('Xếp thực đơn'));
    await settle(tester);
    expect(find.text('Cần Gemini API Key để AI xếp thực đơn'), findsOneWidget);
    expect(adapter.requests, isEmpty);
    await tester.runAsync(() => db.close());
  });

  testWidgets('AI xếp thực đơn: thư viện < 5 món → báo lỗi thân thiện', (
    tester,
  ) async {
    await pumpApp(tester);
    await openPlanTab(tester);
    await tester.tap(find.text('AI xếp thực đơn'));
    await settle(tester);
    await tester.tap(find.text('Xếp thực đơn'));
    await settle(tester);
    expect(find.textContaining('dưới 5 món'), findsOneWidget);
    expect(adapter.requests, isEmpty);
    await tester.runAsync(() => db.close());
  });

  testWidgets('AI xếp thực đơn: xem trước → thay ô trống không đụng ô đã có', (
    tester,
  ) async {
    String slot(String date, String meal, String id) =>
        '{"date":"$date","meal":"$meal","recipeId":"$id","reason":"hợp"}';
    await pumpApp(
      tester,
      recipeCount: 6,
      replies: [
        FakeReply.text(
          '{"plan":[${[slot('2026-12-03', 'lunch', 'builtin-1'), slot('2026-12-03', 'dinner', 'builtin-2'), slot('2026-12-04', 'lunch', 'builtin-3'), slot('2026-12-04', 'dinner', 'builtin-4'), slot('2026-12-05', 'lunch', 'ma-la')].join(',')}]}',
        ),
      ],
    );
    // Ô trưa hôm nay đã có món người dùng tự xếp.
    await tester.runAsync(
      () =>
          MealPlanRepository(db)
              .insert(MealPlanEntryFixture.lunchToday('builtin-6')),
    );
    await openPlanTab(tester);
    await tester.tap(find.text('AI xếp thực đơn'));
    await settle(tester);
    await tester.tap(find.text('3 ngày'));
    await tester.pump();
    await tester.tap(find.text('Xếp thực đơn'));
    await settle(tester);
    expect(find.text('Xem trước thực đơn'), findsOneWidget);
    expect(find.textContaining('bỏ 1 gợi ý không hợp lệ'), findsOneWidget);
    // Chưa áp dụng thì DB chưa đổi.
    var saved = await tester.runAsync(
      () => MealPlanRepository(db).listRange('2026-12-01', '2026-12-31'),
    );
    expect(saved!.length, 1);

    await tester.tap(find.text('Áp dụng: thay các ô trống'));
    await settle(tester);
    saved = await tester.runAsync(
      () => MealPlanRepository(db).listRange('2026-12-01', '2026-12-31'),
    );
    // 1 món có sẵn + 3 ô trống được điền (ô trưa hôm nay giữ nguyên).
    expect(saved!.length, 4);
    expect(
      saved
          .where((e) => e.date == '2026-12-03' && e.meal.code == 'lunch')
          .single
          .recipeId,
      'builtin-6',
    );
    await tester.runAsync(() => db.close());
  });

  testWidgets(
    'AI xếp thực đơn: ghi đè có hộp thoại xác nhận, huỷ thì giữ nguyên',
    (tester) async {
      String slot(String date, String meal, String id) =>
          '{"date":"$date","meal":"$meal","recipeId":"$id","reason":"hợp"}';
      await pumpApp(
        tester,
        recipeCount: 6,
        replies: [
          FakeReply.text(
            '{"plan":[${[slot('2026-12-03', 'lunch', 'builtin-1'), slot('2026-12-03', 'dinner', 'builtin-2'), slot('2026-12-04', 'lunch', 'builtin-3'), slot('2026-12-04', 'dinner', 'builtin-4')].join(',')}]}',
          ),
        ],
      );
      await tester.runAsync(
        () =>
            MealPlanRepository(db)
                .insert(MealPlanEntryFixture.lunchToday('builtin-6')),
      );
      await openPlanTab(tester);
      await tester.tap(find.text('AI xếp thực đơn'));
      await settle(tester);
      await tester.tap(find.text('3 ngày'));
      await tester.pump();
      await tester.tap(find.text('Xếp thực đơn'));
      await settle(tester);

      await tester.tap(find.text('Áp dụng: ghi đè khoảng đã chọn'));
      await tester.pumpAndSettle();
      expect(find.text('Ghi đè thực đơn?'), findsOneWidget);
      await tester.tap(find.text('Huỷ'));
      await settle(tester);
      var saved = await tester.runAsync(
        () => MealPlanRepository(db).listRange('2026-12-01', '2026-12-31'),
      );
      expect(saved!.single.recipeId, 'builtin-6'); // chưa đổi gì

      await tester.tap(find.text('Áp dụng: ghi đè khoảng đã chọn'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ghi đè'));
      await settle(tester);
      saved = await tester.runAsync(
        () => MealPlanRepository(db).listRange('2026-12-01', '2026-12-31'),
      );
      expect(saved!.length, 4);
      expect(saved.map((e) => e.recipeId), isNot(contains('builtin-6')));
      await tester.runAsync(() => db.close());
    },
  );
}

class MealPlanEntryFixture {
  static MealPlanEntry lunchToday(String recipeId) => MealPlanEntry(
    id: 'user-lunch',
    date: '2026-12-03',
    meal: MealType.lunch,
    recipeId: recipeId,
    servings: 4,
    createdAtMs: 0,
  );
}
