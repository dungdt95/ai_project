import 'package:appraisal_app/app.dart';
import 'package:appraisal_app/core/router/app_router.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/report/report_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';
import 'helpers/m4_fakes.dart';
import 'helpers/test_data.dart';
import 'helpers/widget_fakes.dart';

List<Override> overrides(
  FakeItemRepository repo, {
  bool onboarded = true,
  FakeOnboardingRepository? onboarding,
}) => [
  itemRepositoryProvider.overrideWithValue(repo),
  secureKeyStoreProvider.overrideWithValue(MemoryKeyStore()),
  categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
  onboardingRepositoryProvider.overrideWithValue(
    onboarding ?? FakeOnboardingRepository(accepted: onboarded),
  ),
];

void main() {
  testWidgets('khởi động app: bottom nav 2 tab, FAB và chuyển màn', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(FakeItemRepository()),
        child: const GiamDinhApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hồ sơ'), findsWidgets);
    expect(find.text('Cài đặt'), findsOneWidget);
    expect(find.text('Kiểm tra mới'), findsOneWidget);
    expect(find.text('Chưa có hồ sơ nào'), findsOneWidget);

    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.textContaining('API key'), findsWidgets);

    await tester.tap(find.text('Kiểm tra mới'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn danh mục'), findsWidgets);
  });

  testWidgets(
    'chưa đồng ý → chuyển sang Onboarding; "Tôi hiểu" lưu cờ và vào Hồ sơ',
    (tester) async {
      final onboarding = FakeOnboardingRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(FakeItemRepository(), onboarding: onboarding),
          child: const GiamDinhApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tôi hiểu'), findsOneWidget);
      expect(find.text('Kiểm tra mới'), findsNothing);
      expect(find.textContaining('không thay thế'), findsOneWidget);

      await tester.tap(find.text('Tôi hiểu'));
      await tester.pumpAndSettle();

      expect(onboarding.accepted, isTrue);
      expect(find.text('Kiểm tra mới'), findsOneWidget);
      expect(find.text('Tôi hiểu'), findsNothing);
    },
  );

  testWidgets('chưa đồng ý: mở thẳng đường dẫn khác vẫn bị đưa về Onboarding', (
    tester,
  ) async {
    final router = buildRouter(isOnboarded: () => false);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(FakeItemRepository(), onboarded: false),
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    router.go(AppRoutes.newCategory);
    await tester.pumpAndSettle();
    expect(find.text('Tôi hiểu'), findsOneWidget);
    router.go('/check/c1/capture');
    await tester.pumpAndSettle();
    expect(find.text('Tôi hiểu'), findsOneWidget);
  });

  testWidgets('mọi route PLAN §2.4 đều mở được', (tester) async {
    final router = buildRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...overrides(FakeItemRepository()),
          reportServiceProvider.overrideWithValue(FakeReportService()),
          pdfPrinterProvider.overrideWithValue(FakePdfPrinter()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    const expected = {
      AppRoutes.onboarding: 'Tôi hiểu',
      AppRoutes.newCategory: 'Chọn danh mục',
      '/check/c1/capture': 'Chụp ảnh',
      '/check/c1/run': 'Đang phân tích',
      '/item/i1': 'Hồ sơ chi tiết',
      '/item/i1/chat': 'Hỏi đáp',
      '/item/i1/report': 'Báo cáo PDF',
      AppRoutes.settings: 'Cài đặt',
    };
    for (final e in expected.entries) {
      router.go(e.key);
      await tester.pumpAndSettle();
      expect(find.text(e.value), findsWidgets, reason: e.key);
    }
  });
}
