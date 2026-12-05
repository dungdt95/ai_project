import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/home/home_screen.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

void main() {
  late FakeItemRepository repo;

  setUp(() => repo = FakeItemRepository());

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: HomeScreen()),
        ),
        GoRoute(
          path: '/check/:checkId/capture',
          builder: (_, state) =>
              Text('capture:${state.pathParameters['checkId']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('trống: hướng dẫn tạo hồ sơ đầu tiên', (tester) async {
    await pump(tester);
    expect(find.text('Chưa có hồ sơ nào'), findsOneWidget);
    expect(find.textContaining('Kiểm tra mới'), findsOneWidget);
  });

  testWidgets('hiện thẻ nháp "Bản nháp – <danh mục>"; chạm mở màn chụp', (
    tester,
  ) async {
    await repo.createDraft('c1');
    await pump(tester);
    expect(find.text('Bản nháp – Danh mục c1'), findsOneWidget);
    expect(find.text('Bản nháp'), findsOneWidget);

    await tester.tap(find.text('Bản nháp – Danh mục c1'));
    await tester.pumpAndSettle();
    expect(find.text('capture:check1'), findsOneWidget);
  });

  testWidgets('nhấn giữ → Xoá hồ sơ có xác nhận', (tester) async {
    await repo.createDraft('c1');
    await pump(tester);

    await tester.longPress(find.text('Bản nháp – Danh mục c1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.text('Xoá hồ sơ?'), findsOneWidget);

    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    expect(repo.deleted, isEmpty);
    expect(find.text('Bản nháp – Danh mục c1'), findsOneWidget);

    await tester.tap(find.byTooltip('Thao tác'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá hồ sơ'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xoá'));
    await tester.pumpAndSettle();

    expect(repo.deleted, ['item1']);
    expect(find.text('Chưa có hồ sơ nào'), findsOneWidget);
  });

  testWidgets('tìm kiếm và lọc danh mục gửi bộ lọc xuống repository', (
    tester,
  ) async {
    await repo.createDraft('c1');
    await repo.createDraft('c2');
    await pump(tester);

    await tester.enterText(find.byKey(const Key('search_field')), 'trau ba');
    await tester.pumpAndSettle();
    expect(repo.listCalls.last.query, 'trau ba');

    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Danh mục c2'));
    await tester.tap(find.widgetWithText(FilterChip, 'Danh mục c2'));
    await tester.pumpAndSettle();
    expect(repo.listCalls.last.categoryId, 'c2');
  });

  testWidgets('lọc không ra kết quả → thông báo và nút xoá bộ lọc', (
    tester,
  ) async {
    await repo.createDraft('c1');
    await pump(tester);
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Danh mục c2'));
    await tester.tap(find.widgetWithText(FilterChip, 'Danh mục c2'));
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy hồ sơ phù hợp'), findsOneWidget);
    await tester.tap(find.text('Xoá bộ lọc'));
    await tester.pumpAndSettle();
    expect(find.text('Bản nháp – Danh mục c1'), findsOneWidget);
  });

  testWidgets('lỗi tải → hiện lỗi và Thử lại', (tester) async {
    repo.listError = const DataFormatException('Dữ liệu hồ sơ bị lỗi.');
    await pump(tester);
    expect(find.text('Dữ liệu hồ sơ bị lỗi.'), findsOneWidget);

    repo.listError = null;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có hồ sơ nào'), findsOneWidget);
  });
}
