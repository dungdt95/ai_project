import 'dart:convert';

import 'package:cooking_app/app.dart';
import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/core/services/timer_notification_service.dart';
import 'package:cooking_app/data/providers.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/data/seed_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late FakeNotifications notif;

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

  Future<void> pumpApp(WidgetTester tester) async {
    final clock = FakeClock(DateTime(2026, 12, 3, 7));
    late SharedPreferences prefs;
    notif = FakeNotifications();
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
          secureKeyStoreProvider.overrideWithValue(MemoryKeyStore('k')),
          wakelockServiceProvider.overrideWithValue(FakeWakelock()),
          ttsServiceProvider.overrideWithValue(FakeTts()),
          voiceCommandServiceProvider.overrideWithValue(FakeVoice()),
          timerNotificationServiceProvider.overrideWithValue(notif),
        ],
        child: const BepNhaApp(),
      ),
    );
    await settle(tester);
  }

  testWidgets(
    'bottom nav 5 tab, không còn tab Quét AI; tab Thực đơn có 2 tab con',
    (tester) async {
      await pumpApp(tester);
      for (final label in [
        'Trang chủ',
        'Khám phá',
        'Thực đơn',
        'Tủ lạnh',
        'Hồ sơ',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.byType(NavigationDestination), findsNWidgets(5));
      expect(find.text('Quét AI'), findsNothing);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Thực đơn'),
        ),
      );
      await settle(tester);
      expect(find.text('Thực đơn tuần'), findsOneWidget);
      expect(find.text('Đi chợ'), findsOneWidget);
      await tester.runAsync(() => db.close());
    },
  );

  testWidgets(
    'Tủ lạnh: thêm đồ -> nhóm/hạn/nhắc; gợi ý món; Home hiện thẻ; xoá huỷ nhắc',
    (tester) async {
      await pumpApp(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Tủ lạnh'),
        ),
      );
      await settle(tester);
      expect(find.textContaining('Tủ lạnh đang trống'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Trứng');
      await tester.pump();
      // Nhóm tự đoán + hạn gợi ý hiển thị cho người dùng sửa.
      expect(find.text('Thịt, cá, hải sản, trứng'), findsOneWidget);
      expect(find.text('Hạn gợi ý: 2 ngày'), findsOneWidget);
      await tester.tap(find.byTooltip('Thêm vào tủ lạnh'));
      await settle(tester);

      expect(find.text('Trứng'), findsOneWidget);
      expect(find.text('Còn 2 ngày'), findsOneWidget);
      // Hạn 2 ngày nữa (5/12) -> nhắc 08:00 ngày 4/12, id 2001, kênh hạn dùng.
      expect(notif.scheduled.keys, [2001]);
      expect(
        notif.scheduled[2001]!.atMs,
        DateTime(2026, 12, 4, 8).millisecondsSinceEpoch,
      );
      expect(
        notif.scheduled[2001]!.channel,
        NotificationChannelKind.pantryExpiry,
      );

      // Gợi ý món từ tủ lạnh.
      await tester.tap(find.text('Gợi ý món'));
      await settle(tester);
      expect(find.text('Thịt kho trứng'), findsOneWidget);
      expect(
        find.text('Có 1/1 nguyên liệu\nDùng đồ sắp hết hạn'),
        findsOneWidget,
      );
      expect(find.text('Hỏi AI gợi ý thêm'), findsOneWidget);

      // Home: Sắp hết hạn + Nấu được ngay.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Trang chủ'),
        ),
      );
      await settle(tester);
      expect(find.text('Sắp hết hạn'), findsOneWidget);
      expect(find.text('Nấu được ngay từ tủ lạnh'), findsOneWidget);

      // Xoá ("Đã dùng hết") huỷ nhắc.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Tủ lạnh'),
        ),
      );
      await settle(tester);
      await tester.tap(find.text('Đồ trong tủ'));
      await settle(tester);
      await tester.tap(find.byTooltip('Tuỳ chọn cho Trứng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đã dùng hết'));
      await settle(tester);
      expect(notif.scheduled, isEmpty);
      expect(find.textContaining('Tủ lạnh đang trống'), findsOneWidget);
      await tester.runAsync(() => db.close());
    },
  );

  testWidgets('Home mở /scan; "Lưu vào tủ lạnh" thêm chip, bỏ trùng', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Hôm nay có gì trong tủ lạnh?'));
    await settle(tester);
    expect(find.text('Quét AI'), findsOneWidget); // tiêu đề màn, không phải tab

    Future<void> addChip(String name) async {
      await tester.enterText(find.byType(TextField).first, name);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }

    await addChip('Cà chua');
    await addChip('Trứng');
    await tester.tap(find.text('Lưu vào tủ lạnh'));
    await settle(tester);
    expect(find.text('Đã lưu 2 nguyên liệu vào tủ lạnh'), findsOneWidget);

    await tester.tap(find.text('Lưu vào tủ lạnh'));
    await settle(tester);
    expect(find.textContaining('Đã lưu 0 nguyên liệu'), findsOneWidget);
    expect(find.textContaining('bỏ qua 2 món đã có'), findsOneWidget);

    await tester.pageBack();
    await settle(tester);
    expect(find.text('Hôm nay có gì trong tủ lạnh?'), findsOneWidget);
    await tester.runAsync(() => db.close());
  });
}
