import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/capture/category_picker_screen.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

void main() {
  late FakeItemRepository repo;

  setUp(() => repo = FakeItemRepository());

  Future<void> pump(WidgetTester tester, {Override? catalog}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/new/category',
      routes: [
        GoRoute(
          path: '/new/category',
          builder: (_, _) => const CategoryPickerScreen(),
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
          catalog ??
              categoryCatalogProvider.overrideWith(
                (ref) async => fakeCatalog(),
              ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'hiện thẻ danh mục từ dữ liệu; chọn → tạo nháp và sang màn chụp',
    (tester) async {
      await pump(tester);
      expect(find.text('Chọn danh mục'), findsOneWidget);
      expect(find.text('Danh mục c1'), findsOneWidget);
      expect(find.text('Danh mục c2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('category_c2')));
      await tester.pumpAndSettle();

      expect(repo.createdCategories, ['c2']);
      expect(find.text('capture:check1'), findsOneWidget);
    },
  );

  testWidgets('lỗi đọc danh mục → hiện lỗi và nút Thử lại', (tester) async {
    var calls = 0;
    await pump(
      tester,
      catalog: categoryCatalogProvider.overrideWith((ref) async {
        calls++;
        if (calls == 1) {
          throw const DataFormatException('File danh mục bị hỏng.');
        }
        return fakeCatalog();
      }),
    );
    expect(find.text('File danh mục bị hỏng.'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Danh mục c1'), findsOneWidget);
  });
}
