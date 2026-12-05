import 'package:appraisal_app/app.dart';
import 'package:appraisal_app/core/router/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('khởi động app: bottom nav 2 tab, FAB và chuyển màn', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: GiamDinhApp()));
    await tester.pumpAndSettle();

    expect(find.text('Hồ sơ'), findsWidgets);
    expect(find.text('Cài đặt'), findsOneWidget);
    expect(find.text('Kiểm tra mới'), findsOneWidget);

    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.textContaining('API key'), findsOneWidget);

    await tester.tap(find.text('Kiểm tra mới'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn danh mục'), findsWidgets);
  });

  testWidgets('mọi route PLAN §2.4 đều mở được', (tester) async {
    final router = buildRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    const expected = {
      AppRoutes.onboarding: 'Chào mừng',
      AppRoutes.newCategory: 'Chọn danh mục',
      '/check/c1/capture': 'Chụp ảnh',
      '/check/c1/run': 'Đang phân tích',
      '/item/i1': 'Hồ sơ chi tiết',
      '/item/i1/chat': 'Hỏi đáp',
      '/item/i1/report': 'Báo cáo',
      AppRoutes.settings: 'Cài đặt',
    };
    for (final e in expected.entries) {
      router.go(e.key);
      await tester.pumpAndSettle();
      expect(find.text(e.value), findsWidgets, reason: e.key);
    }
  });
}
