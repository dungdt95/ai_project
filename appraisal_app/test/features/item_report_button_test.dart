import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/item/item_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fakes.dart';
import '../helpers/test_data.dart';
import 'm3_item_screen_test.dart' show seed;

void main() {
  testWidgets(
    'biểu tượng Xuất báo cáo PDF trên thanh tiêu đề mở /item/:id/report kèm lượt đang xem (360×640)',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/item/i1',
        routes: [
          GoRoute(
            path: '/item/:id',
            builder: (_, s) => ItemScreen(itemId: s.pathParameters['id'] ?? ''),
            routes: [
              GoRoute(
                path: 'report',
                builder: (_, s) => Scaffold(
                  body: Text('report:${s.uri.queryParameters['check']}'),
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            itemRepositoryProvider.overrideWithValue(seed()),
            categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
            secureKeyStoreProvider.overrideWithValue(MemoryKeyStore()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('report_button')), findsOneWidget);
      expect(find.byTooltip('Xuất báo cáo PDF'), findsOneWidget);
      await tester.tap(find.byKey(const Key('report_button')));
      await tester.pumpAndSettle();
      expect(find.text('report:c2'), findsOneWidget);
    },
  );
}
