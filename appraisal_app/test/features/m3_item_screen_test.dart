import 'dart:async';

import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/data/analysis_service.dart' show AiReadiness;
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/item/item_screen.dart';
import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/analysis_result.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/check_photo.dart';
import 'package:appraisal_app/models/identify_result.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/item.dart';
import 'package:appraisal_app/models/price_estimate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/m3_fakes.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

const _day = 24 * 3600 * 1000;
final int _t1 = DateTime(2026, 2, 1).millisecondsSinceEpoch;
final int _t2 = _t1 + 7 * _day;

IdentifyResult _identify(String category) => IdentifyResult(
  isAnalyzable: true,
  categoryId: category,
  name: 'Đối tượng thử',
  identifyConfidence: 90,
);

AnalysisResult _result(
  String summary, {
  HealthStatus status = HealthStatus.healthy,
  ComparisonModule? comparison,
  ConditionModule? condition,
}) => AnalysisResult(
  summary: summary,
  confidence: 80,
  health: condition == null
      ? HealthModule(status: status, urgency: Urgency.none)
      : null,
  condition: condition,
  comparison: comparison,
  photoIds: const [],
);

CheckPhoto _photo(String id, String checkId, String slot) => CheckPhoto(
  id: id,
  checkId: checkId,
  slotId: slot,
  fileName: '$id.jpg',
  width: 10,
  height: 10,
  quality: ImageQuality.unknown,
  sortOrder: 0,
  createdAt: 1,
);

/// Hồ sơ có 2 lần đã xong (c1 cũ, c2 mới nhất).
FakeItemRepository seed({
  String category = 'c1',
  Map<String, Object?> answers = const {},
  Map<String, Object?>? priceJson,
  AnalysisResult? first,
  AnalysisResult? second,
  bool withPending = false,
  int? purchasePrice,
}) {
  final repo = FakeItemRepository();
  repo.items['i1'] = Item(
    id: 'i1',
    title: 'Hồ sơ thử',
    categoryId: category,
    notes: '',
    tags: const [],
    isFavorite: false,
    purchasePrice: purchasePrice,
    purchaseCurrency: purchasePrice == null ? null : 'VND',
    latestCheckId: 'c2',
    searchText: '',
    createdAt: 1,
    updatedAt: 1,
  );
  Check make(
    String id,
    int at,
    AnalysisResult r, {
    Map<String, Object?>? price,
  }) => Check(
    id: id,
    itemId: 'i1',
    state: CheckState.done,
    contextAnswers: answers,
    identifyJson: _identify(category).toJson(),
    resultJson: r.toJson(),
    priceJson: price,
    createdAt: at,
    updatedAt: at,
  );
  repo.checks['c1'] = make('c1', _t1, first ?? _result('Kết quả lần 1'));
  repo.checks['c2'] = make(
    'c2',
    _t2,
    second ??
        _result(
          'Kết quả lần 2',
          status: HealthStatus.unhealthy,
          comparison: const ComparisonModule(
            trend: ComparisonTrend.worse,
            notes: 'Lá vàng nhiều hơn',
          ),
        ),
    price: priceJson,
  );
  if (withPending) {
    repo.checks['c3'] = Check(
      id: 'c3',
      itemId: 'i1',
      state: CheckState.draft,
      contextAnswers: answers,
      createdAt: _t2 + _day,
      updatedAt: _t2 + _day,
    );
  }
  repo.photos['c1'] = [_photo('p1', 'c1', 's1')];
  repo.photos['c2'] = [_photo('p2', 'c2', 's1')];
  return repo;
}

Future<void> reveal(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    f,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

Future<void> scrollToTop(WidgetTester tester) async {
  await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
  await tester.pumpAndSettle();
}

void main() {
  late FakePriceService prices;
  late FakeLinkOpener links;
  late FakeReadyAnalysis analysis;

  setUp(() {
    prices = FakePriceService();
    links = FakeLinkOpener();
    analysis = FakeReadyAnalysis();
  });

  Future<GoRouter> pump(
    WidgetTester tester,
    FakeItemRepository repo, {
    Size size = const Size(360, 640),
    double textScale = 1,
    bool realCategories = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/item/i1',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('home-page')),
        GoRoute(
          path: '/item/:id',
          builder: (_, s) => ItemScreen(itemId: s.pathParameters['id'] ?? ''),
          routes: [
            GoRoute(
              path: 'chat',
              builder: (_, _) => const Scaffold(body: Text('chat-page')),
            ),
          ],
        ),
        GoRoute(
          path: '/check/:id/capture',
          builder: (_, s) =>
              Scaffold(body: Text('capture:${s.pathParameters['id']}')),
        ),
        GoRoute(path: '/settings', builder: (_, _) => const Text('settings')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith(
            (ref) async => realCategories ? realCatalog() : fakeCatalog(),
          ),
          priceServiceProvider.overrideWithValue(prices),
          linkOpenerProvider.overrideWithValue(links),
          analysisServiceProvider.overrideWithValue(analysis),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  group('dòng thời gian', () {
    testWidgets(
      'mặc định xem lần mới nhất; mới nhất ở trên; có ngày, nhãn, xu hướng bằng chữ',
      (tester) async {
        await pump(tester, seed());
        expect(find.text('Kết quả lần 2'), findsOneWidget);
        expect(find.text('Kết quả lần 1'), findsNothing);
        await reveal(tester, find.text('Dòng thời gian (2 lần)'));
        expect(find.text('Dòng thời gian (2 lần)'), findsOneWidget);
        await reveal(tester, find.byKey(const Key('timeline_c1')));
        expect(find.text('01/02/2026'), findsOneWidget);
        expect(find.text('08/02/2026'), findsOneWidget);
        expect(
          find.text('↓ Xấu đi'),
          findsWidgets,
        ); // thẻ So sánh + dòng thời gian
        expect(find.text('Lần đầu'), findsOneWidget);
        expect(find.text('Có vấn đề'), findsWidgets);
        expect(find.text('Khoẻ'), findsWidgets);
        final top = tester.getTopLeft(find.byKey(const Key('timeline_c2'))).dy;
        final bottom = tester
            .getTopLeft(find.byKey(const Key('timeline_c1')))
            .dy;
        expect(top, lessThan(bottom));
      },
    );

    testWidgets(
      'chạm lần cũ → hiện kết quả lần đó + banner, "Xem mới nhất" quay lại',
      (tester) async {
        await pump(tester, seed());
        await reveal(tester, find.byKey(const Key('timeline_c1')));
        await tester.tap(find.byKey(const Key('timeline_c1')));
        await tester.pumpAndSettle();
        await scrollToTop(tester);
        expect(
          find.text('Đang xem lần kiểm tra ngày 01/02/2026'),
          findsOneWidget,
        );
        expect(find.text('Kết quả lần 1'), findsOneWidget);
        expect(find.text('Kết quả lần 2'), findsNothing);

        await tester.tap(find.byKey(const Key('view_latest_button')));
        await tester.pumpAndSettle();
        expect(find.text('Kết quả lần 2'), findsOneWidget);
        expect(find.textContaining('Đang xem lần kiểm tra'), findsNothing);
      },
    );

    testWidgets('thẻ So sánh hiện xu hướng + ghi chú', (tester) async {
      await pump(tester, seed());
      await reveal(tester, find.text('So sánh lần trước'));
      expect(find.text('Lá vàng nhiều hơn'), findsOneWidget);
    });

    testWidgets('lần đầu không có thẻ So sánh', (tester) async {
      await pump(tester, seed());
      await reveal(tester, find.byKey(const Key('timeline_c1')));
      await tester.tap(find.byKey(const Key('timeline_c1')));
      await tester.pumpAndSettle();
      expect(find.text('So sánh lần trước'), findsNothing);
    });

    testWidgets(
      'xoá lần kiểm tra: hỏi xác nhận, Huỷ không xoá, Xoá gọi repository',
      (tester) async {
        final repo = seed();
        await pump(tester, repo);
        await reveal(tester, find.byKey(const Key('timeline_c1')));
        final del = find.descendant(
          of: find.byKey(const Key('timeline_c1')),
          matching: find.byTooltip('Xoá lần kiểm tra này'),
        );
        await tester.tap(del);
        await tester.pumpAndSettle();
        expect(find.text('Xoá lần kiểm tra này?'), findsOneWidget);
        expect(find.textContaining('01/02/2026'), findsWidgets);
        await tester.tap(find.text('Huỷ'));
        await tester.pumpAndSettle();
        expect(repo.deletedChecks, isEmpty);

        await tester.tap(del);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xoá'));
        await tester.pumpAndSettle();
        expect(repo.deletedChecks, ['c1']);
      },
    );

    testWidgets('xoá lỗi (lượt duy nhất) → thông báo tiếng Việt, không crash', (
      tester,
    ) async {
      final repo = seed()..deleteCheckError = const FormatException('x');
      await pump(tester, repo);
      await reveal(tester, find.byKey(const Key('timeline_c1')));
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('timeline_c1')),
          matching: find.byTooltip('Xoá lần kiểm tra này'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xoá'));
      await tester.pumpAndSettle();
      expect(
        find.text('Không xoá được lần kiểm tra. Hãy thử lại.'),
        findsOneWidget,
      );
    });
  });

  group('ảnh cùng ô qua các lần', () {
    testWidgets(
      'chip ô có ảnh ở ≥ 2 lần; PageView vuốt ngang theo thời gian, có ngày',
      (tester) async {
        await pump(tester, seed());
        await reveal(tester, find.byKey(const Key('slot_history_s1')));
        expect(find.text('Ô 1 (2)'), findsOneWidget);
        await tester.tap(find.byKey(const Key('slot_history_s1')));
        await tester.pumpAndSettle();
        expect(find.byType(PageView), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('slot_history_caption')))
              .data,
          '01/02/2026 · lần 1/2',
        );
        await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.byKey(const Key('slot_history_caption')))
              .data,
          '08/02/2026 · lần 2/2',
        );
        await tester.tap(find.byTooltip('Đóng'));
        await tester.pumpAndSettle();
        expect(find.byType(PageView), findsNothing);
      },
    );

    testWidgets('ô chỉ có ảnh ở một lần: không có chip', (tester) async {
      final repo = seed();
      repo.photos['c1'] = [_photo('p1', 'c1', 's2')];
      await pump(tester, repo);
      await reveal(tester, find.byKey(const Key('timeline_c1')));
      expect(find.byKey(const Key('slot_history_s1')), findsNothing);
      expect(find.byKey(const Key('slot_history_s2')), findsNothing);
    });
  });

  group('kiểm tra lại + hỏi thêm', () {
    testWidgets(
      '"Kiểm tra lại" gọi startRecheck rồi mở màn chụp của lượt mới',
      (tester) async {
        final repo = seed();
        await pump(tester, repo);
        expect(find.text('Kiểm tra lại'), findsOneWidget);
        await tester.tap(find.byKey(const Key('recheck_button')));
        await tester.pumpAndSettle();
        expect(repo.recheckCalls, ['i1']);
        expect(find.text('capture:recheck1'), findsOneWidget);
      },
    );

    testWidgets(
      'bấm "Kiểm tra lại" hai lần liên tiếp: chỉ gọi startRecheck một lần',
      (tester) async {
        final repo = seed();
        await pump(tester, repo);
        final finder = find.byKey(const Key('recheck_button'));
        await tester.tap(finder);
        await tester.tap(finder, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(repo.recheckCalls, ['i1']);
      },
    );

    testWidgets('đang có lượt dở → nút đổi thành "Tiếp tục kiểm tra dở"', (
      tester,
    ) async {
      await pump(tester, seed(withPending: true));
      expect(find.text('Tiếp tục kiểm tra dở'), findsOneWidget);
      expect(find.text('Kiểm tra lại'), findsNothing);
    });

    testWidgets('"Hỏi thêm" mở màn chat', (tester) async {
      await pump(tester, seed());
      await tester.tap(find.byKey(const Key('chat_button')));
      await tester.pumpAndSettle();
      expect(find.text('chat-page'), findsOneWidget);
    });

    testWidgets('hồ sơ chưa có kết quả: không có nút Kiểm tra lại / Hỏi thêm', (
      tester,
    ) async {
      final repo = FakeItemRepository();
      await repo.createDraft('c1');
      repo.items['item1'] = Item(
        id: 'i1',
        title: 'x',
        categoryId: 'c1',
        notes: '',
        tags: const [],
        isFavorite: false,
        latestCheckId: 'check1',
        searchText: '',
        createdAt: 1,
        updatedAt: 1,
      );
      repo.items['i1'] = repo.items.remove('item1') as Item;
      repo.checks['check1'] = repo.checks['check1']!;
      await pump(tester, repo);
      expect(find.byKey(const Key('recheck_button')), findsNothing);
      expect(find.byKey(const Key('chat_button')), findsNothing);
    });
  });

  group('thẻ Giá', () {
    final clothingAnswers = <String, Object?>{'want_price': true};
    final clothingResult = _result(
      'Áo ổn',
      condition: const ConditionModule(grade: ConditionGrade.b),
    );

    Future<void> showPrice(WidgetTester tester, FakeItemRepository repo) async {
      await pump(tester, repo, realCategories: true);
      await reveal(tester, find.text('Giá bán lại'));
    }

    FakeItemRepository clothing(Map<String, Object?>? price) => seed(
      category: 'clothing',
      answers: clothingAnswers,
      priceJson: price,
      first: clothingResult,
      second: clothingResult,
    );

    testWidgets('có nguồn: khoảng giá, căn cứ, nút nguồn mở bằng LinkOpener', (
      tester,
    ) async {
      await showPrice(
        tester,
        clothing(
          const PriceEstimate(
            currency: 'VND',
            low: 150000,
            high: 250000,
            basis: 'Áo tương tự bán 150-250k',
            grounded: true,
            sources: [PriceSource(uri: 'https://shop.vn/a', title: 'Shop A')],
          ).toJson(),
        ),
      );
      expect(find.textContaining('150.000'), findsOneWidget);
      expect(find.textContaining('250.000'), findsOneWidget);
      expect(find.textContaining('Áo tương tự bán 150-250k'), findsOneWidget);
      expect(find.text('Nguồn tham khảo'), findsOneWidget);
      expect(find.text('AI ước lượng, không có nguồn tham khảo'), findsNothing);
      await tester.tap(find.byKey(const Key('price_source_https://shop.vn/a')));
      await tester.pumpAndSettle();
      expect(links.opened, ['https://shop.vn/a']);
    });

    testWidgets('không mở được liên kết → thông báo', (tester) async {
      links.success = false;
      await showPrice(
        tester,
        clothing(
          const PriceEstimate(
            currency: 'VND',
            low: 1,
            high: 2,
            grounded: true,
            sources: [PriceSource(uri: 'https://x.vn', title: 'X')],
          ).toJson(),
        ),
      );
      await tester.tap(find.byKey(const Key('price_source_https://x.vn')));
      await tester.pumpAndSettle();
      expect(find.text('Không mở được liên kết này.'), findsOneWidget);
    });

    testWidgets('không nguồn: nhãn "AI ước lượng, không có nguồn tham khảo"', (
      tester,
    ) async {
      await showPrice(
        tester,
        clothing(
          const PriceEstimate(
            currency: 'VND',
            low: 100000,
            high: 100000,
          ).toJson(),
        ),
      );
      expect(
        find.text('AI ước lượng, không có nguồn tham khảo'),
        findsOneWidget,
      );
      expect(find.text('Nguồn tham khảo'), findsNothing);
    });

    testWidgets('likely_fake / nhận dạng thấp: "Chưa đủ cơ sở ước giá"', (
      tester,
    ) async {
      await showPrice(
        tester,
        clothing(
          const PriceEstimate.insufficient(PriceSkipReason.likelyFake).toJson(),
        ),
      );
      expect(find.text('Chưa đủ cơ sở ước giá'), findsOneWidget);
      expect(find.textContaining('hàng giả'), findsOneWidget);
    });

    testWidgets(
      'chưa có giá: "Không ước giá được" + Thử lại gọi PriceService; kết quả phân tích vẫn hiện',
      (tester) async {
        await showPrice(tester, clothing(null));
        expect(find.text('Không ước giá được'), findsOneWidget);
        expect(find.text('Áo ổn'), findsOneWidget);
        await tester.tap(find.text('Thử lại'));
        await tester.pumpAndSettle();
        expect(prices.calls, ['c2']);
      },
    );

    testWidgets('Thử lại lỗi: hiện thông báo AI, nút Thử lại còn', (
      tester,
    ) async {
      prices.error = const AiException('Key tạm hết hạn mức (429).');
      await showPrice(tester, clothing(null));
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Key tạm hết hạn mức (429).'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
    });

    testWidgets('đang thử lại: có thanh tiến trình, không gọi trùng', (
      tester,
    ) async {
      prices.hold = Completer<void>();
      await showPrice(tester, clothing(null));
      await tester.tap(find.text('Thử lại'));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
      prices.hold?.complete();
      await tester.pumpAndSettle();
      expect(prices.calls, hasLength(1));
    });

    testWidgets('chưa có key: dẫn tới hộp thoại Cài đặt, không gọi dịch vụ', (
      tester,
    ) async {
      analysis.ready = AiReadiness.missingKey;
      await showPrice(tester, clothing(null));
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có API key'), findsOneWidget);
      expect(prices.calls, isEmpty);
    });

    testWidgets('không bật price → không có thẻ Giá', (tester) async {
      await pump(
        tester,
        seed(
          category: 'clothing',
          answers: const {'want_price': false},
          first: clothingResult,
          second: clothingResult,
        ),
        realCategories: true,
      );
      await reveal(tester, find.byKey(const Key('timeline_c1')));
      expect(find.text('Giá bán lại'), findsNothing);
    });

    testWidgets('360x640, chữ x1.5, nhiều nguồn dài: không tràn', (
      tester,
    ) async {
      await pump(
        tester,
        clothing(
          PriceEstimate(
            currency: 'VND',
            low: 1500000,
            high: 2500000,
            basis: 'Căn cứ rất dài ' * 20,
            grounded: true,
            sources: [
              for (var i = 0; i < 4; i++)
                PriceSource(
                  uri: 'https://shop$i.vn/${'duong-dan-dai-' * 5}',
                  title: 'Tiêu đề nguồn tham khảo rất dài số $i ' * 4,
                ),
            ],
          ).toJson(),
        ),
        textScale: 1.5,
        realCategories: true,
      );
      await reveal(tester, find.text('Giá bán lại'));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('sửa thông tin + giá mua', () {
    testWidgets(
      'quần áo: nhập giá mua "1.200.000", mặc định VND, lưu qua repository',
      (tester) async {
        final repo = seed(category: 'clothing');
        await pump(tester, repo, realCategories: true);
        await tester.tap(find.byType(PopupMenuButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sửa tên / ghi chú'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('edit_price')), findsOneWidget);
        expect(find.text('VND'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('edit_price')),
          '1.200.000',
        );
        await tester.tap(find.text('Lưu'));
        await tester.pumpAndSettle();
        expect(repo.purchases.single.price, 1200000);
        expect(repo.purchases.single.currency, 'VND');
      },
    );

    testWidgets('giá mua không hợp lệ: báo lỗi, không đóng hộp thoại', (
      tester,
    ) async {
      final repo = seed(category: 'clothing');
      await pump(tester, repo, realCategories: true);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sửa tên / ghi chú'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('edit_price')), 'abc');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hãy nhập số lớn hơn 0'), findsOneWidget);
      expect(repo.purchases, isEmpty);
    });

    testWidgets('ô giá trống = xoá giá; danh mục khác không có ô giá', (
      tester,
    ) async {
      final repo = seed(category: 'clothing', purchasePrice: 500000);
      await pump(tester, repo, realCategories: true);
      expect(find.byKey(const Key('purchase_price_text')), findsOneWidget);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sửa tên / ghi chú'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('edit_price')), '');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(repo.purchases.single.price, isNull);

      final plant = seed();
      await pump(tester, plant);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sửa tên / ghi chú'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('edit_price')), findsNothing);
    });

    testWidgets('hiển thị giá mua đã lưu theo định dạng tiền', (tester) async {
      await pump(
        tester,
        seed(category: 'clothing', purchasePrice: 1200000),
        realCategories: true,
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('purchase_price_text'))).data,
        contains('1.200.000'),
      );
    });
  });

  testWidgets('360x640 chữ x1.5 với dòng thời gian: không tràn', (
    tester,
  ) async {
    await pump(tester, seed(withPending: true), textScale: 1.5);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
