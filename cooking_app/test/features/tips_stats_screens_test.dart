import 'package:cooking_app/data/stats_providers.dart';
import 'package:cooking_app/features/learn/skill_detail_screen.dart';
import 'package:cooking_app/features/recipes/explore_screen.dart';
import 'package:cooking_app/features/stats/streak_card.dart';
import 'package:cooking_app/models/stats_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/m7_env.dart';

void main() {
  sqfliteFfiInit();

  void tallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 7000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('Mẹo bếp', () {
    testWidgets(
      'tab Mẹo bếp: danh sách, tìm không dấu, mở chi tiết + kỹ năng liên quan',
      (tester) async {
        tallScreen(tester);
        final env = M7Env();
        await env.pump(tester, location: '/recipes?tab=tips');
        expect(find.byType(ExploreScreen), findsOneWidget);
        expect(find.text('Khử mùi tanh cá thế nào?'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'khu tanh');
        await env.settle(tester);
        expect(find.text('Khử mùi tanh cá thế nào?'), findsOneWidget);
        expect(find.text('Cứu canh mặn'), findsNothing);
        expect(find.text('Luộc trứng lòng đào'), findsNothing);

        await tester.tap(find.text('Khử mùi tanh cá thế nào?'));
        await env.settle(tester);
        expect(find.textContaining('muối hạt và vài lát gừng'), findsOneWidget);
        expect(find.text('Kỹ năng liên quan'), findsOneWidget);
        expect(find.text('Sơ chế thịt cá (khử mùi)'), findsOneWidget);
        await env.dispose(tester);
      },
    );

    testWidgets('lọc nhóm và lọc "Thay thế nguyên liệu"', (tester) async {
      tallScreen(tester);
      final env = M7Env();
      await env.pump(tester, location: '/recipes?tab=tips');
      final subChip = find.widgetWithText(ChoiceChip, 'Thay thế nguyên liệu');
      await tester.scrollUntilVisible(
        subChip,
        300,
        scrollable: find.descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(subChip);
      await env.settle(tester);
      expect(find.text('Thay thế Giấm'), findsOneWidget);
      expect(find.text('Khử mùi tanh cá thế nào?'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Cứu bếp'));
      await env.settle(tester);
      expect(find.text('Thay thế Giấm'), findsNothing);
      expect(find.textContaining('mặn quá'), findsWidgets);
      await env.dispose(tester);
    });

    testWidgets('chi tiết mục thay thế hiện tỉ lệ và ghi chú', (tester) async {
      tallScreen(tester);
      final env = M7Env();
      await env.pump(tester, location: '/tips/sub-mat-ong');
      expect(find.text('Thiếu Mật ong? Dùng thay:'), findsOneWidget);
      expect(find.textContaining('Tỉ lệ:'), findsWidgets);
      expect(find.textContaining('dưới 1 tuổi'), findsOneWidget);
      await env.dispose(tester);
    });

    testWidgets('mẹo không tồn tại: thông báo, không màn trắng', (
      tester,
    ) async {
      final env = M7Env();
      await env.pump(tester, location: '/tips/khong-co');
      expect(find.text('Không tìm thấy mẹo này.'), findsOneWidget);
      await env.dispose(tester);
    });

    testWidgets(
      'không có kết quả → thông báo + Hỏi AI Chef gửi câu hỏi (có key)',
      (tester) async {
        tallScreen(tester);
        final env = M7Env(
          replies: [FakeReply.text('Dùng nước cốt chanh nhé.')],
        );
        await env.pump(tester, location: '/recipes?tab=tips');
        await tester.enterText(find.byType(TextField), 'xyzxyz thay bang gi');
        await env.settle(tester);
        expect(find.textContaining('Chưa có mẹo nào khớp'), findsOneWidget);

        await tester.tap(find.text('Không thấy câu trả lời? Hỏi AI Chef'));
        await env.settle(tester);
        // Câu đang tìm được chuyển thành câu hỏi.
        expect(find.text('xyzxyz thay bang gi'), findsWidgets);
        await tester.tap(find.widgetWithText(FilledButton, 'Hỏi'));
        await env.settle(tester);
        expect(find.text('Dùng nước cốt chanh nhé.'), findsOneWidget);
        expect(env.adapter.requests, hasLength(1));
        expect(
          env.adapter.requests.single.headers['x-goog-api-key'],
          'KEY-THU',
        );
        await env.dispose(tester);
      },
    );

    testWidgets(
      'Hỏi AI Chef khi chưa có key → hướng dẫn nhập key, không gọi mạng',
      (tester) async {
        tallScreen(tester);
        final env = M7Env(hasKey: false);
        await env.pump(tester, location: '/recipes?tab=tips');
        await tester.tap(find.text('Không thấy câu trả lời? Hỏi AI Chef'));
        await env.settle(tester);
        expect(find.text('Cần API Key để hỏi AI Chef'), findsOneWidget);
        expect(env.adapter.requests, isEmpty);
        await env.dispose(tester);
      },
    );

    testWidgets('lỗi AI hiện thông báo tiếng Việt thân thiện', (tester) async {
      tallScreen(tester);
      final env = M7Env(replies: [const FakeReply(429, '{}')]);
      await env.pump(tester, location: '/recipes?tab=tips');
      await tester.tap(find.text('Không thấy câu trả lời? Hỏi AI Chef'));
      await env.settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, '').last,
        'Cách nấu cơm?',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Hỏi'));
      await env.settle(tester);
      expect(find.textContaining('hạn mức'), findsOneWidget);
      await env.dispose(tester);
    });

    testWidgets(
      'chi tiết kỹ năng có mục "Mẹo liên quan" dẫn tới chi tiết mẹo',
      (tester) async {
        tallScreen(tester);
        final env = M7Env();
        await env.pump(tester, location: '/learn/nau-com');
        expect(find.byType(SkillDetailScreen), findsOneWidget);
        expect(find.text('Mẹo liên quan'), findsOneWidget);
        await tester.ensureVisible(
          find.text('Nấu cơm ngon, tơi xốp bằng nồi cơm điện?'),
        );
        await tester.tap(find.text('Nấu cơm ngon, tơi xốp bằng nồi cơm điện?'));
        await env.settle(tester);
        expect(find.textContaining('Vo gạo nhẹ tay'), findsOneWidget);
        await env.dispose(tester);
      },
    );

    testWidgets(
      'Chi tiết món: 🔄 chỉ ở nguyên liệu có mục thay thế và mở đúng mục',
      (tester) async {
        tallScreen(tester);
        final env = M7Env();
        await env.pump(
          tester,
          seed: () => env.recipes.syncBuiltin([
            testRecipe(
              id: 'builtin-dh',
              title: 'Bò xào',
              overrides: {
                'ingredients': [
                  {
                    'name': 'Dầu hào',
                    'quantity': 2,
                    'unit': 'thìa canh',
                    'isOptional': false,
                    'substituteHint': null,
                  },
                  {
                    'name': 'Thịt bò thăn',
                    'quantity': 300,
                    'unit': 'g',
                    'isOptional': false,
                    'substituteHint': null,
                  },
                ],
              },
            ),
          ]),
        );
        env.router.push('/recipes/builtin-dh');
        await env.settle(tester);
        expect(
          find.text('🔄'),
          findsOneWidget,
        ); // chỉ Dầu hào, không phải Thịt bò thăn
        await tester.tap(find.text('🔄'));
        await env.settle(tester);
        expect(find.text('Thiếu Dầu hào? Dùng thay:'), findsOneWidget);
        await env.dispose(tester);
      },
    );
  });

  group('Thống kê', () {
    Future<void> seedLogs(M7Env env) async {
      Future<void> at(String id, DateTime t, int servings) =>
          env.db.db.insert('cooking_logs', {
            'recipe_id': id,
            'cooked_at_ms': t.millisecondsSinceEpoch,
            'servings': servings,
          });
      await at('builtin-test', DateTime(2026, 12, 3, 8), 4);
      await at('builtin-test', DateTime(2026, 12, 2, 8), 4);
      await at('mon-da-xoa', DateTime(2026, 12, 1, 8), 2);
    }

    testWidgets(
      'màn Thống kê: streak, số liệu, tiết kiệm ước tính, biểu đồ, huy hiệu',
      (tester) async {
        tallScreen(tester);
        final env = M7Env();
        await env.pump(tester, location: '/stats', seed: () => seedLogs(env));
        expect(find.text('🔥 3'), findsOneWidget);
        expect(find.text('Ngày liên tiếp hiện tại'), findsOneWidget);
        expect(find.text('Món đã chinh phục'), findsOneWidget);
        expect(
          find.text('2'),
          findsWidgets,
        ); // 2 món khác nhau (kể cả món đã xoá)
        // Tuần này (T2 30/11 → CN): 3 lần, 10 suất × 20.000 = 200.000.
        expect(find.text('200.000 ₫'), findsOneWidget);
        expect(find.text('Tiết kiệm (ước tính)'), findsOneWidget);
        expect(find.textContaining('chỉ là con số tham khảo'), findsOneWidget);
        expect(find.text('Số lần nấu 8 tuần gần nhất'), findsOneWidget);
        expect(find.text('T2 30/11'), findsOneWidget);
        expect(find.text('Bữa đầu tiên'), findsOneWidget);
        expect(find.text('Lửa nhỏ'), findsOneWidget);
        expect(find.text('Đã đạt'), findsNWidgets(2)); // first-cook + streak-3
        expect(find.text('0/7 ngày'), findsNothing);
        expect(find.text('3/7 ngày'), findsOneWidget);
        expect(find.text('2/10 món'), findsOneWidget);

        await tester.tap(find.text('Toàn bộ'));
        await env.settle(tester);
        expect(find.text('200.000 ₫'), findsOneWidget);
        await env.dispose(tester);
      },
    );

    testWidgets('không có dữ liệu: vẫn hiển thị, không crash', (tester) async {
      tallScreen(tester);
      final env = M7Env();
      await env.pump(tester, location: '/stats');
      expect(find.text('🔥 0'), findsOneWidget);
      expect(find.text('0 ₫'), findsOneWidget);
      expect(find.text('Đã đạt'), findsNothing);
      expect(find.text('0/3 ngày'), findsOneWidget);
      await env.dispose(tester);
    });

    testWidgets('chỉnh giá: sai khoảng báo lỗi; hợp lệ cập nhật và lưu', (
      tester,
    ) async {
      tallScreen(tester);
      final env = M7Env();
      await env.pump(tester, location: '/stats', seed: () => seedLogs(env));
      await tester.tap(find.text('Chỉnh giá'));
      await env.settle(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '2000000');
      await tester.tap(find.text('Lưu'));
      await env.settle(tester);
      expect(find.text('Nhập số từ 0 đến 1.000.000 đồng.'), findsOneWidget);

      await tester.enterText(fields.at(0), '50000');
      await tester.enterText(fields.at(1), '25000');
      await tester.tap(find.text('Lưu'));
      await env.settle(tester);
      // 10 suất × 25.000
      expect(find.text('250.000 ₫'), findsOneWidget);
      expect(
        env.container.read(statsSettingsProvider),
        const StatsSettings(outsideMealPrice: 50000, homeMealPrice: 25000),
      );
      expect(env.prefs.getString('stats_settings'), contains('50000'));
      await env.dispose(tester);
    });

    testWidgets('Home: thẻ streak hiện khi đã nấu, chạm mở Thống kê', (
      tester,
    ) async {
      final env = M7Env(now: DateTime(2026, 12, 3, 7), realHome: true);
      await env.pump(tester, seed: () => seedLogs(env));
      expect(find.byType(StreakCard), findsOneWidget);
      expect(find.text('🔥 3 ngày liên tiếp'), findsOneWidget);
      expect(find.textContaining('Hôm nay bạn đã nấu rồi'), findsOneWidget);
      await tester.tap(find.text('🔥 3 ngày liên tiếp'));
      await env.settle(tester);
      expect(find.text('Thống kê & huy hiệu'), findsOneWidget);
      await env.dispose(tester);
    });

    testWidgets(
      'Home: chưa nấu hôm nay mà hôm qua có → streak vẫn hiện + nhắc giữ chuỗi',
      (tester) async {
        final env = M7Env(now: DateTime(2026, 12, 3, 7), realHome: true);
        await env.pump(
          tester,
          seed: () => env.db.db.insert('cooking_logs', {
            'recipe_id': 'builtin-test',
            'cooked_at_ms': DateTime(2026, 12, 2, 19).millisecondsSinceEpoch,
            'servings': 4,
          }),
        );
        expect(find.text('🔥 1 ngày liên tiếp'), findsOneWidget);
        expect(find.textContaining('để giữ chuỗi'), findsOneWidget);
        await env.dispose(tester);
      },
    );

    testWidgets('Home: chưa nấu lần nào → không có thẻ streak', (tester) async {
      final env = M7Env(now: DateTime(2026, 12, 3, 7), realHome: true);
      await env.pump(tester);
      expect(find.textContaining('ngày liên tiếp'), findsNothing);
      await env.dispose(tester);
    });
  });

  group('Cài đặt nhắc nấu ăn', () {
    testWidgets('mặc định tắt; bật → đặt id 3001; đổi giờ; tắt → huỷ', (
      tester,
    ) async {
      tallScreen(tester);
      final env = M7Env();
      await env.pump(tester, location: '/settings-real');
      final sw = find.widgetWithText(SwitchListTile, 'Nhắc nấu ăn hằng ngày');
      expect(tester.widget<SwitchListTile>(sw).value, isFalse);
      expect(find.text('17:00'), findsOneWidget);
      expect(env.notifications.scheduled, isEmpty);

      await tester.ensureVisible(sw);
      await tester.tap(sw);
      await env.settle(tester);
      expect(tester.widget<SwitchListTile>(sw).value, isTrue);
      expect(env.notifications.scheduled.keys, [3001]);
      expect(env.prefs.getBool('daily_reminder_enabled'), isTrue);

      // Đổi giờ qua hộp chọn giờ.
      await tester.tap(find.text('Giờ nhắc'));
      await env.settle(tester);
      expect(find.byType(TimePickerDialog), findsOneWidget);
      await tester.tap(find.text('OK'));
      await env.settle(tester);

      await tester.tap(sw);
      await env.settle(tester);
      expect(tester.widget<SwitchListTile>(sw).value, isFalse);
      expect(env.notifications.scheduled, isEmpty);
      expect(env.notifications.cancelled, contains(3001));
      await env.dispose(tester);
    });

    testWidgets('bị từ chối quyền thông báo → SnackBar hướng dẫn', (
      tester,
    ) async {
      tallScreen(tester);
      final env = M7Env();
      env.notifications.permissionResult = false;
      await env.pump(tester, location: '/settings-real');
      final sw = find.widgetWithText(SwitchListTile, 'Nhắc nấu ăn hằng ngày');
      await tester.ensureVisible(sw);
      await tester.tap(sw);
      await env.settle(tester);
      expect(find.textContaining('Chưa có quyền thông báo'), findsOneWidget);
      await env.dispose(tester);
    });
  });
}
