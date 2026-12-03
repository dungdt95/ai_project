import 'package:cooking_app/data/providers.dart';
import 'package:cooking_app/data/skill_providers.dart';
import 'package:cooking_app/models/skill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/m7_env.dart';

void main() {
  sqfliteFfiInit();

  /// Màn rất cao để ListView dựng hết các mục (danh sách dựng lười).
  void tallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 7000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Seed thêm các món thực hành dùng trong test (id thật của seed v2).
  Future<void> Function() practiceSeed(M7Env env, List<String> ids) =>
      () => env.recipes.syncBuiltin([
        testRecipe(id: 'builtin-test', title: 'Thịt kho trứng'),
        for (final id in ids) testRecipe(id: id, title: 'Món $id'),
      ]);

  Future<Map<String, SkillProgress>> progress(WidgetTester tester, M7Env env) =>
      env.run(tester, () => env.container.read(skillRepositoryProvider).all());

  testWidgets(
    'Khám phá có 3 tab con; mặc định mở Món ăn, /recipes?tab=learn mở Lộ trình',
    (tester) async {
      final env = M7Env();
      await env.pump(tester, location: '/recipes');
      expect(find.text('Món ăn'), findsOneWidget);
      expect(find.text('Lộ trình học'), findsOneWidget);
      expect(find.text('Mẹo bếp'), findsOneWidget);
      expect(
        find.text('Thịt kho trứng'),
        findsWidgets,
      ); // tab Món ăn hiện danh sách
      await env.dispose(tester);

      final env2 = M7Env();
      await env2.pump(tester, location: '/recipes?tab=learn');
      expect(find.text('Cấp 1 · Cơ bản'), findsOneWidget);
      await env2.dispose(tester);
    },
  );

  testWidgets(
    'tab Lộ trình học: 3 cấp, % tiến độ, bài đề xuất, mở được mọi bài (khoá mềm)',
    (tester) async {
      tallScreen(tester);
      final env = M7Env();
      await env.pump(tester, location: '/recipes');
      await tester.tap(find.text('Lộ trình học'));
      await env.settle(tester);

      expect(find.text('Cấp 1 · Cơ bản'), findsOneWidget);
      expect(find.text('0/7 · 0%'), findsNWidgets(2)); // cấp 1 và cấp 2
      expect(find.text('0/3 · 0%'), findsOneWidget); // cấp 3
      expect(find.text('An toàn & cầm dao'), findsOneWidget);
      expect(find.text('Học tiếp'), findsOneWidget); // đúng 1 bài đề xuất
      // Cấp 2, 3 nằm cuối danh sách: cuộn tới vẫn thấy và mở được (khoá mềm).
      expect(find.text('Cấp 3 · Nâng cao'), findsOneWidget);
      await tester.tap(find.text('Bánh không cần lò'));
      await env.settle(tester);
      expect(find.text('Tôi đã nắm được'), findsOneWidget);
      await env.dispose(tester);
    },
  );

  testWidgets(
    'chi tiết bài có món thực hành: hiện nội dung, nút nấu món, KHÔNG có nút "đã nắm được"',
    (tester) async {
      tallScreen(tester);
      final env = M7Env();
      await env.pump(
        tester,
        location: '/learn/nau-com',
        seed: practiceSeed(env, ['builtin-com-trang']),
      );
      expect(find.text('Nấu cơm ngon'), findsWidgets);
      expect(find.text('Vì sao quan trọng'), findsOneWidget);
      expect(find.text('Ghi nhớ nhanh'), findsOneWidget);
      expect(find.text('Thực hành'), findsOneWidget);
      expect(find.text('Món builtin-com-trang'), findsOneWidget);
      expect(find.text('Nấu món này'), findsOneWidget);
      expect(find.text('Tôi đã nắm được'), findsNothing);
      await env.dispose(tester);
    },
  );

  testWidgets('bài không tồn tại: thông báo, không màn trắng', (tester) async {
    final env = M7Env();
    await env.pump(tester, location: '/learn/khong-co');
    expect(find.text('Không tìm thấy bài học này.'), findsOneWidget);
    await env.dispose(tester);
  });

  testWidgets(
    '"Tôi đã nắm được" → hoàn thành thủ công; "Đánh dấu chưa xong" → xoá',
    (tester) async {
      tallScreen(tester);
      final env = M7Env();
      await env.pump(tester, location: '/learn/banh-khong-can-lo');
      expect(find.text('Đã hoàn thành kỹ năng này'), findsNothing);
      await tester.ensureVisible(find.text('Tôi đã nắm được'));
      await tester.tap(find.text('Tôi đã nắm được'));
      await env.settle(tester);

      expect(find.text('Đã hoàn thành kỹ năng này'), findsOneWidget);
      expect(find.textContaining('tự đánh dấu'), findsOneWidget);
      expect(find.text('Tôi đã nắm được'), findsNothing);
      final done = await progress(tester, env);
      expect(done['banh-khong-can-lo']!.method, SkillMethod.manual);

      await tester.ensureVisible(find.text('Đánh dấu chưa xong'));
      await tester.tap(find.text('Đánh dấu chưa xong'));
      await env.settle(tester);
      expect(find.text('Đã hoàn thành kỹ năng này'), findsNothing);
      expect(find.text('Tôi đã nắm được'), findsOneWidget);
      expect(await progress(tester, env), isEmpty);
      await env.dispose(tester);
    },
  );

  testWidgets(
    'nấu xong món thực hành → tự hoàn thành kỹ năng + SnackBar chúc mừng',
    (tester) async {
      final env = M7Env();
      await env.pump(tester, seed: practiceSeed(env, ['builtin-com-trang']));
      env.router.push('/cook/builtin-com-trang?servings=4');
      await env.settle(tester);
      await tester.tap(find.text('Hoàn thành'));
      await env.settle(tester);
      await tester.tap(find.text('Bỏ qua')); // sheet nhật ký
      await env.settle(tester);

      expect(
        find.textContaining('🎉 Hoàn thành kỹ năng: Nấu cơm ngon'),
        findsOneWidget,
      );
      final done = await progress(tester, env);
      expect(done.keys, ['nau-com']);
      expect(done['nau-com']!.method, SkillMethod.cooked);
      expect(done['nau-com']!.completedAtMs, env.clock.nowMs());
      await env.dispose(tester);
    },
  );

  testWidgets(
    'nấu món không thuộc lộ trình: không có SnackBar kỹ năng, không ghi tiến độ',
    (tester) async {
      final env = M7Env();
      await env.pump(tester);
      env.router.push('/cook/builtin-test?servings=4');
      await env.settle(tester);
      await tester.tap(find.text('Hoàn thành'));
      await env.settle(tester);
      await tester.tap(find.text('Bỏ qua'));
      await env.settle(tester);
      expect(find.textContaining('Hoàn thành kỹ năng'), findsNothing);
      expect(find.textContaining('Đã nấu xong'), findsOneWidget);
      expect(await progress(tester, env), isEmpty);
      await env.dispose(tester);
    },
  );

  testWidgets(
    'bản nháp AI: Lưu rồi nấu xong vẫn ghi log đúng và không làm hỏng lộ trình',
    (tester) async {
      final env = M7Env();
      await env.pump(tester);
      env.container
          .read(draftRecipesProvider.notifier)
          .put(testRecipe(id: 'draft-abc', overrides: {'source': 'ai_saved'}));
      env.router.push('/cook/draft-abc?servings=4');
      await env.settle(tester);
      await tester.tap(find.text('Hoàn thành'));
      await env.settle(tester);
      await tester.tap(find.text('Lưu'));
      await env.settle(tester);
      await tester.tap(find.text('Bỏ qua'));
      await env.settle(tester);
      expect(find.text('TRANG CHỦ'), findsOneWidget);
      expect(find.textContaining('Hoàn thành kỹ năng'), findsNothing);
      expect(await progress(tester, env), isEmpty);
      await env.dispose(tester);
    },
  );

  testWidgets(
    'Home: thẻ "Bài học tiếp theo" trỏ tới kỹ năng chưa xong đầu tiên',
    (tester) async {
      final env = M7Env(now: DateTime(2026, 12, 3, 7), realHome: true);
      await env.pump(tester);
      expect(find.text('Bài học tiếp theo'), findsOneWidget);
      expect(find.textContaining('An toàn & cầm dao'), findsOneWidget);

      // Xong bài đầu → thẻ chuyển sang bài kế tiếp.
      await env.run(
        tester,
        () => env.container
            .read(skillRepositoryProvider)
            .complete('an-toan-cam-dao', SkillMethod.manual),
      );
      env.container.read(skillRevisionProvider.notifier).bump();
      await env.settle(tester);
      expect(find.textContaining('Sơ chế rau củ'), findsOneWidget);

      await tester.tap(find.text('Bài học tiếp theo'));
      await env.settle(tester);
      expect(find.text('Vì sao quan trọng'), findsOneWidget);
      await env.dispose(tester);
    },
  );

  testWidgets('Home: xong cả 17 bài thì ẩn thẻ', (tester) async {
    final env = M7Env(now: DateTime(2026, 12, 3, 7), realHome: true);
    await env.pump(tester);
    final content = await env.run(
      tester,
      () => env.container.read(skillContentProvider.future),
    );
    await env.run(tester, () async {
      for (final s in content.skills) {
        await env.container
            .read(skillRepositoryProvider)
            .complete(s.id, SkillMethod.manual);
      }
    });
    env.container.read(skillRevisionProvider.notifier).bump();
    await env.settle(tester);
    expect(find.text('Bài học tiếp theo'), findsNothing);
    await env.dispose(tester);
  });
}
