import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/chat/chat_screen.dart';
import 'package:appraisal_app/features/item/item_screen.dart';
import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/analysis_result.dart';
import 'package:appraisal_app/models/chat_message.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/check_photo.dart';
import 'package:appraisal_app/models/identify_result.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/item.dart';
import 'package:appraisal_app/models/price_estimate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/m3_fakes.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

/// Tải nặng 360x640, chữ x1.3, Light/Dark cho các màn M3: hồ sơ có 30 lượt, thẻ giá 10 nguồn
/// tiêu đề dài, hỏi đáp 50 tin dài.
const _day = 24 * 3600 * 1000;
final int _t0 = DateTime(2026, 1, 1).millisecondsSinceEpoch;

IdentifyResult _identify(String category) => IdentifyResult(
  isAnalyzable: true,
  categoryId: category,
  name: 'Đối tượng thử',
  identifyConfidence: 90,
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

/// Hồ sơ [count] lượt đã xong, lượt cuối là mới nhất.
FakeItemRepository seedMany(
  int count, {
  String category = 'c1',
  Map<String, Object?> answers = const {},
  Map<String, Object?>? priceJson,
  AnalysisResult Function(int i)? resultOf,
}) {
  final repo = FakeItemRepository();
  repo.items['i1'] = Item(
    id: 'i1',
    title: 'Hồ sơ có rất nhiều lần kiểm tra ${'dài ' * 12}',
    categoryId: category,
    notes: 'Ghi chú dài ${'chữ ' * 40}',
    tags: const [],
    isFavorite: false,
    latestCheckId: 'c$count',
    searchText: '',
    createdAt: 1,
    updatedAt: 1,
  );
  const health = [
    HealthStatus.healthy,
    HealthStatus.minorIssues,
    HealthStatus.unhealthy,
    HealthStatus.critical,
  ];
  const trends = ComparisonTrend.values;
  for (var i = 1; i <= count; i++) {
    final result =
        resultOf?.call(i) ??
        AnalysisResult(
          summary: 'Kết quả lần $i ${'tóm tắt dài ' * 6}',
          confidence: 80,
          health: HealthModule(
            status: health[i % health.length],
            urgency: i % health.length == 3 ? Urgency.urgent : Urgency.none,
          ),
          comparison: i == 1
              ? null
              : ComparisonModule(
                  trend: trends[i % trends.length],
                  notes: 'Ghi chú so sánh lần $i ${'dài ' * 20}',
                ),
          photoIds: const [],
        );
    repo.checks['c$i'] = Check(
      id: 'c$i',
      itemId: 'i1',
      state: CheckState.done,
      contextAnswers: answers,
      identifyJson: _identify(category).toJson(),
      resultJson: result.toJson(),
      priceJson: i == count ? priceJson : null,
      createdAt: _t0 + i * _day,
      updatedAt: _t0 + i * _day,
    );
    repo.photos['c$i'] = [_photo('p$i', 'c$i', 's1')];
  }
  return repo;
}

Future<void> reveal(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    f,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(f);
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

  Future<void> pumpItem(
    WidgetTester tester,
    FakeItemRepository repo, {
    double textScale = 1.3,
    bool dark = false,
    bool realCategories = false,
    List<Override> extra = const [],
  }) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/item/i1',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('home')),
        GoRoute(
          path: '/item/:id',
          builder: (_, s) => ItemScreen(itemId: s.pathParameters['id'] ?? ''),
          routes: [
            GoRoute(
              path: 'chat',
              builder: (_, _) => const Scaffold(body: Text('chat')),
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
          ...extra,
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Cuộn từng đoạn tới hết trang, kiểm tra không có lỗi layout ở mọi đoạn.
  Future<void> scrollThrough(WidgetTester tester, {int steps = 60}) async {
    final list = find.byType(Scrollable).first;
    for (var i = 0; i < steps; i++) {
      await tester.drag(list, const Offset(0, -400));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'bước cuộn $i');
    }
    await tester.pumpAndSettle();
  }

  group('xoá lượt đang xem', () {
    Future<void> deleteTile(WidgetTester tester, String id) async {
      final tile = find.byKey(Key('timeline_$id'));
      await reveal(tester, tile);
      await tester.tap(
        find.descendant(
          of: tile,
          matching: find.byTooltip('Xoá lần kiểm tra này'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xoá'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'đang xem lượt cũ rồi xoá chính nó → quay về lượt mới nhất, không còn banner',
      (tester) async {
        final repo = _withRealDeleteCheck(seedMany(3));
        await pumpItem(tester, repo);
        final c1 = find.byKey(const Key('timeline_c1'));
        await reveal(tester, c1);
        await tester.tap(c1);
        await tester.pumpAndSettle();
        await deleteTile(tester, 'c1');
        expect(repo.deletedChecks, ['c1']);
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, 100000),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Đang xem lần kiểm tra'), findsNothing);
        expect(find.textContaining('Kết quả lần 3'), findsOneWidget);
        await reveal(tester, find.text('Dòng thời gian (2 lần)'));
        expect(find.text('Dòng thời gian (2 lần)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('xoá lượt MỚI NHẤT đang xem → hiện lượt xong liền trước', (
      tester,
    ) async {
      final repo = _withRealDeleteCheck(seedMany(3));
      await pumpItem(tester, repo);
      await deleteTile(tester, 'c3');
      expect(repo.deletedChecks, ['c3']);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 100000));
      await tester.pumpAndSettle();
      expect(find.textContaining('Kết quả lần 2'), findsOneWidget);
      expect(find.textContaining('Kết quả lần 3'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'xoá xuống còn 1 lượt: không còn nút xoá nào trên dòng thời gian',
      (tester) async {
        final repo = seedMany(2);
        await pumpItem(tester, repo);
        await deleteTile(tester, 'c1');
        await reveal(tester, find.byKey(const Key('timeline_c2')));
        expect(find.byTooltip('Xoá lần kiểm tra này'), findsNothing);
      },
    );
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'Dark' : 'Light';

    group('hồ sơ 30 lượt ($mode, 360x640, chữ x1.3)', () {
      testWidgets('dòng thời gian đủ 30 dòng, cuộn hết không tràn', (
        tester,
      ) async {
        await pumpItem(tester, seedMany(30), dark: dark);
        expect(tester.takeException(), isNull);
        await scrollThrough(tester);
        expect(find.text('Dòng thời gian (30 lần)'), findsOneWidget);
        expect(find.byKey(const Key('timeline_c1')), findsOneWidget);
        expect(find.text('Lần đầu'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
        'chạm lượt cũ nhất rồi quay lại mới nhất: không tràn, banner đúng',
        (tester) async {
          await pumpItem(tester, seedMany(30), dark: dark);
          final c1 = find.byKey(const Key('timeline_c1'));
          await reveal(tester, c1);
          await tester.tap(c1);
          await tester.pumpAndSettle();
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, 100000),
          );
          await tester.pumpAndSettle();
          expect(
            find.textContaining('Đang xem lần kiểm tra ngày 02/01/2026'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const Key('view_latest_button')));
          await tester.pumpAndSettle();
          expect(find.textContaining('Đang xem lần kiểm tra'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'nút xoá một lượt giữa chừng: hộp thoại xác nhận hiển thị đủ ở màn nhỏ',
        (tester) async {
          final repo = seedMany(30);
          await pumpItem(tester, repo, dark: dark);
          final tile = find.byKey(const Key('timeline_c15'));
          await reveal(tester, tile);
          await tester.tap(
            find.descendant(of: tile, matching: find.byType(IconButton)),
          );
          await tester.pumpAndSettle();
          expect(find.text('Xoá lần kiểm tra này?'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Huỷ'));
          await tester.pumpAndSettle();
          expect(repo.deletedChecks, isEmpty);
        },
      );
    });

    group('thẻ giá ($mode, 360x640, chữ x1.3)', () {
      final clothingResult = AnalysisResult(
        summary: 'Áo ổn',
        confidence: 80,
        condition: const ConditionModule(grade: ConditionGrade.b),
        photoIds: const [],
      );

      FakeItemRepository clothing(Map<String, Object?>? price) => seedMany(
        2,
        category: 'clothing',
        answers: const {'want_price': true},
        priceJson: price,
        resultOf: (_) => clothingResult,
      );

      testWidgets(
        '10 nguồn tiêu đề rất dài + khoảng giá hàng nghìn tỉ: không tràn',
        (tester) async {
          final price = PriceEstimate(
            currency: 'VND',
            low: 1500000000000,
            high: 2500000000000,
            basis: 'Căn cứ rất dài ${'lặp lại ' * 40}',
            grounded: true,
            sources: [
              for (var i = 0; i < 10; i++)
                PriceSource(
                  uri: 'https://cua-hang-$i.vn/${'duong-dan-dai-' * 8}',
                  title:
                      'Tiêu đề nguồn tham khảo rất rất dài số $i ${'abcdefghij ' * 8}',
                ),
            ],
          );
          await pumpItem(
            tester,
            clothing(price.toJson()),
            dark: dark,
            realCategories: true,
          );
          final card = find.text('Giá bán lại');
          await tester.scrollUntilVisible(
            card,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(card);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Nguồn tham khảo'), findsOneWidget);
          for (var i = 0; i < 10; i++) {
            await tester.ensureVisible(
              find.byKey(Key('price_source_${price.sources[i].uri}')),
            );
            await tester.pump();
            expect(tester.takeException(), isNull, reason: 'nguồn $i');
          }
          // Chạm nguồn cuối: mở bằng LinkOpener, không lỗi.
          await tester.tap(
            find.byKey(Key('price_source_${price.sources[9].uri}')),
          );
          await tester.pumpAndSettle();
          expect(links.opened, [price.sources[9].uri]);
        },
      );

      testWidgets(
        'đổi tiền tệ trong Cài đặt sang USD sau khi đã có giá VND: vẫn hiển thị theo đồng đã lưu',
        (tester) async {
          final saved = const PriceEstimate(
            currency: 'VND',
            low: 150000,
            high: 250000,
            basis: 'x',
          );
          await pumpItem(
            tester,
            clothing(saved.toJson()),
            dark: dark,
            realCategories: true,
            extra: [currencyProvider.overrideWith(() => _FixedCurrency('USD'))],
          );
          final card = find.text('Giá bán lại');
          await tester.scrollUntilVisible(
            card,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.textContaining('150.000'), findsOneWidget);
          expect(find.textContaining('₫'), findsWidgets);
          expect(find.textContaining(r'$150'), findsNothing);
        },
      );

      testWidgets(
        'giá lưu bằng USD, cài đặt VND: hiển thị "\$" và số không bị đổi',
        (tester) async {
          final saved = const PriceEstimate(
            currency: 'USD',
            low: 20,
            high: 35.5,
            basis: 'x',
          );
          await pumpItem(
            tester,
            clothing(saved.toJson()),
            dark: dark,
            realCategories: true,
          );
          final card = find.text('Giá bán lại');
          await tester.scrollUntilVisible(
            card,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.textContaining(r'$20'), findsOneWidget);
          expect(find.textContaining(r'$35.50'), findsOneWidget);
        },
      );

      testWidgets(
        'price_json hỏng: thẻ "Không ước giá được" + Thử lại gọi dịch vụ đúng một lần',
        (tester) async {
          await pumpItem(
            tester,
            clothing({'low': 'abc', 'high': -1}),
            dark: dark,
            realCategories: true,
          );
          final card = find.text('Giá bán lại');
          await tester.scrollUntilVisible(
            card,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('Không ước giá được'), findsOneWidget);
          await reveal(tester, find.text('Thử lại'));
          await tester.tap(find.text('Thử lại'));
          await tester.pumpAndSettle();
          expect(prices.calls, ['c2']);
          expect(tester.takeException(), isNull);
        },
      );
    });

    group('hỏi đáp 50 tin ($mode, 360x640, chữ x1.3)', () {
      late FakeChatService chat;
      late FakeImagePickerService picker;
      late FakeItemRepository repo;

      setUp(() {
        chat = FakeChatService();
        picker = FakeImagePickerService();
        repo = FakeItemRepository();
      });

      Future<void> pumpChat(WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              chatServiceProvider.overrideWithValue(chat),
              analysisServiceProvider.overrideWithValue(analysis),
              imagePickerServiceProvider.overrideWithValue(picker),
              itemRepositoryProvider.overrideWithValue(repo),
            ],
            child: MaterialApp(
              theme: dark ? ThemeData.dark() : ThemeData.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: const ChatScreen(itemId: 'i1'),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      void fill(int n) {
        for (var i = 1; i <= n; i++) {
          chat.store.add(
            ChatMessage(
              id: 'm$i',
              itemId: 'i1',
              role: i.isOdd ? ChatRole.user : ChatRole.model,
              text: i % 7 == 0
                  ? hiddenChatNotice
                  : 'Tin số $i ${'nội dung rất dài tiếng Việt có dấu ' * 12} '
                        '${'https://liên-kết-không-có-khoảng-trắng/' * 3}',
              photoIds: i % 5 == 0 ? const ['x', 'y'] : const [],
              createdAt: i,
            ),
          );
        }
      }

      testWidgets(
        'cuộn từ cuối lên đầu không tràn; tin ẩn và ảnh hỏng hiển thị được',
        (tester) async {
          fill(50);
          await pumpChat(tester);
          expect(tester.takeException(), isNull);
          final list = find.byType(Scrollable).first;
          for (var i = 0; i < 40; i++) {
            await tester.drag(list, const Offset(0, 500));
            await tester.pump();
            expect(tester.takeException(), isNull, reason: 'bước $i');
          }
          await tester.pumpAndSettle();
          expect(find.byIcon(Icons.broken_image_outlined), findsWidgets);
        },
      );

      testWidgets(
        'tin thứ 51 gặp lỗi + hai ảnh chờ: không tràn, không lộ chi tiết lỗi, có Gửi lại',
        (tester) async {
          fill(50);
          await pumpChat(tester);
          await tester.tap(find.byKey(const Key('chat_attach')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Chụp ảnh'));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('chat_attach')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Chụp ảnh'));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('draft_remove_1')), findsOneWidget);
          await tester.enterText(
            find.byKey(const Key('chat_input')),
            'Câu hỏi rất dài ${'x ' * 300}',
          );
          chat.replyErrors.add(Exception('chi tiết nội bộ không được lộ'));
          await tester.tap(find.byKey(const Key('chat_send')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.textContaining('chi tiết nội bộ'), findsNothing);
          expect(find.byKey(const Key('chat_retry')), findsOneWidget);
        },
      );
    });
  }
}

/// Repository giả nhưng `deleteCheck` cập nhật `latest_check_id` như repository thật.
class _RealDeleteRepo extends FakeItemRepository {
  @override
  Future<void> deleteCheck(String checkId) async {
    final itemId = checks[checkId]?.itemId;
    await super.deleteCheck(checkId);
    final item = items[itemId];
    if (item == null) return;
    final remaining = checks.values.where((c) => c.itemId == itemId).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    items[item.id] = Item.fromRow({
      ...item.toRow(),
      'latest_check_id': remaining.lastOrNull?.id,
    });
  }
}

FakeItemRepository _withRealDeleteCheck(FakeItemRepository src) {
  final repo = _RealDeleteRepo()
    ..items.addAll(src.items)
    ..checks.addAll(src.checks)
    ..photos.addAll(src.photos);
  return repo;
}

class _FixedCurrency extends CurrencyNotifier {
  _FixedCurrency(this.value);

  final String value;

  @override
  String build() => value;
}
