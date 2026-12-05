import 'dart:async';
import 'dart:typed_data';

import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/currency_repository.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/analysis/run_screen.dart';
import 'package:appraisal_app/features/capture/capture_screen.dart';
import 'package:appraisal_app/features/home/home_screen.dart';
import 'package:appraisal_app/features/settings/settings_screen.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/identify_result.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/item.dart';
import 'package:appraisal_app/models/status_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/m3_fakes.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

void main() {
  void setPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('lọc theo trạng thái ở trang chủ', () {
    late FakeItemRepository repo;

    Future<void> pumpHome(WidgetTester tester) async {
      setPhone(tester);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: HomeScreen()),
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

    setUp(() => repo = FakeItemRepository());

    testWidgets('có đủ 5 chip trạng thái; chạm chọn / chạm lại bỏ chọn', (
      tester,
    ) async {
      await pumpHome(tester);
      for (final st in StatusFilter.values) {
        expect(find.byKey(Key('status_${st.name}')), findsOneWidget);
      }
      await tester.tap(find.byKey(const Key('status_urgent')));
      await tester.pumpAndSettle();
      expect(repo.listCalls.last.status, StatusFilter.urgent);
      expect(
        tester
            .widget<FilterChip>(find.byKey(const Key('status_urgent')))
            .selected,
        isTrue,
      );
      await tester.ensureVisible(find.byKey(const Key('status_healthy')));
      await tester.tap(find.byKey(const Key('status_healthy')));
      await tester.pumpAndSettle();
      expect(repo.listCalls.last.status, StatusFilter.healthy);
      expect(
        tester
            .widget<FilterChip>(find.byKey(const Key('status_urgent')))
            .selected,
        isFalse,
      );
      await tester.ensureVisible(find.byKey(const Key('status_healthy')));
      await tester.tap(find.byKey(const Key('status_healthy')));
      await tester.pumpAndSettle();
      expect(repo.listCalls.last.status, isNull);
    });

    testWidgets(
      'không có hồ sơ khớp: thông báo lọc + "Xoá bộ lọc" bỏ cả trạng thái',
      (tester) async {
        await pumpHome(tester);
        repo.listError = null;
        await tester.ensureVisible(find.byKey(const Key('status_draft')));
        await tester.tap(find.byKey(const Key('status_draft')));
        await tester.pumpAndSettle();
        // Fake không lọc theo trạng thái nhưng danh sách trống nên rơi vào màn trống có lọc.
        expect(find.text('Không tìm thấy hồ sơ phù hợp'), findsOneWidget);
        await tester.tap(find.text('Xoá bộ lọc'));
        await tester.pumpAndSettle();
        expect(repo.listCalls.last.status, isNull);
        expect(find.text('Chưa có hồ sơ nào'), findsOneWidget);
      },
    );

    testWidgets('360x640: hàng chip trạng thái cuộn ngang, không tràn', (
      tester,
    ) async {
      await pumpHome(tester);
      await tester.drag(
        find.byKey(const Key('status_filters')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('status_draft')), findsOneWidget);
    });
  });

  group('cài đặt tiền tệ', () {
    late SharedPreferences prefs;

    Future<void> pumpSettings(
      WidgetTester tester,
      Map<String, Object> initial,
    ) async {
      SharedPreferences.setMockInitialValues(initial);
      prefs = await SharedPreferences.getInstance();
      setPhone(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureKeyStoreProvider.overrideWithValue(MemoryKeyStore()),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
        ),
      );
      await tester.pumpAndSettle();
    }

    SegmentedButton<String> selector(WidgetTester tester) =>
        tester.widget<SegmentedButton<String>>(
          find.byKey(const Key('currency_selector')),
        );

    testWidgets('mặc định VND; chọn USD lưu vào SharedPreferences', (
      tester,
    ) async {
      await pumpSettings(tester, {});
      await tester.scrollUntilVisible(
        find.byKey(const Key('currency_selector')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(selector(tester).selected, {'VND'});
      await tester.tap(find.text('USD'));
      await tester.pumpAndSettle();
      expect(selector(tester).selected, {'USD'});
      expect(prefs.getString(CurrencyRepository.prefsKey), 'USD');
      expect(CurrencyRepository(prefs).load(), 'USD');
    });

    testWidgets('giá trị đã lưu được đọc lại; giá trị lạ → VND', (
      tester,
    ) async {
      await pumpSettings(tester, {CurrencyRepository.prefsKey: 'USD'});
      await tester.scrollUntilVisible(
        find.byKey(const Key('currency_selector')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(selector(tester).selected, {'USD'});

      SharedPreferences.setMockInitialValues({
        CurrencyRepository.prefsKey: 'XYZ',
      });
      final p = await SharedPreferences.getInstance();
      expect(CurrencyRepository(p).load(), 'VND');
    });
  });

  group('màn Đang phân tích: bước Ước giá', () {
    late FakeReadyAnalysis analysis;

    setUp(() => analysis = FakeReadyAnalysis());

    Future<void> pumpRun(WidgetTester tester) async {
      setPhone(tester);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const RunScreen(checkId: 'c1'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [analysisServiceProvider.overrideWithValue(analysis)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
    }

    testWidgets('chưa tới bước giá: không có dòng "Ước giá"', (tester) async {
      final gate = Completer<AnalysisOutcome>();
      analysis.onAnalyze = (id, token, onStep) {
        onStep?.call(AnalysisStep.saving);
        return gate.future;
      };
      await pumpRun(tester);
      await tester.pump();
      await tester.pump();
      expect(find.text('Lưu kết quả'), findsOneWidget);
      expect(find.text('Ước giá'), findsNothing);
      gate.complete(const AnalysisOutcome.rejected('xong'));
      await tester.pumpAndSettle();
    });

    testWidgets('tới bước giá: hiện dòng "Ước giá", các bước trước đã xong', (
      tester,
    ) async {
      final gate = Completer<AnalysisOutcome>();
      analysis.onAnalyze = (id, token, onStep) {
        onStep?.call(AnalysisStep.pricing);
        return gate.future;
      };
      await pumpRun(tester);
      await tester.pump();
      await tester.pump();
      expect(find.text('Ước giá'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNWidgets(4));
      gate.complete(const AnalysisOutcome.rejected('xong'));
      await tester.pumpAndSettle();
    });
  });

  group('kiểm tra lại ở màn Chụp', () {
    late FakeItemRepository repo;
    late FakeReadyAnalysis analysis;

    IdentifyResult identify() => const IdentifyResult(
      isAnalyzable: true,
      categoryId: 'c1',
      name: 'Trầu bà',
      identifyConfidence: 90,
    );

    setUp(() async {
      repo = FakeItemRepository();
      analysis = FakeReadyAnalysis();
      repo.items['i1'] = Item(
        id: 'i1',
        title: 'Cây',
        categoryId: 'c1',
        notes: '',
        tags: const [],
        isFavorite: false,
        latestCheckId: 'c1',
        searchText: '',
        createdAt: 1,
        updatedAt: 1,
      );
      repo.checks['c1'] = Check(
        id: 'c1',
        itemId: 'i1',
        state: CheckState.done,
        contextAnswers: const {},
        identifyJson: identify().toJson(),
        resultJson: const {'summary': 's', 'confidence': 1},
        createdAt: 1,
        updatedAt: 1,
      );
      repo.checks['rc'] = Check(
        id: 'rc',
        itemId: 'i1',
        state: CheckState.draft,
        contextAnswers: const {'q_text': 'Ban công'},
        identifyJson: identify().toJson(),
        createdAt: 2,
        updatedAt: 2,
      );
      await repo.addPhoto(
        checkId: 'rc',
        slotId: 's1',
        jpegBytes: Uint8List(0),
        width: 1,
        height: 1,
        quality: ImageQuality.unknown,
      );
    });

    Future<GoRouter> pumpCapture(
      WidgetTester tester, {
      String checkId = 'rc',
    }) async {
      setPhone(tester);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (ctx, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => ctx.push('/check/$checkId/capture'),
                  child: const Text('mo-man-chup'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/check/:id/capture',
            builder: (_, s) =>
                CaptureScreen(checkId: s.pathParameters['id'] ?? ''),
          ),
          GoRoute(
            path: '/check/:id/run',
            builder: (_, _) => const _PopWithItem(),
          ),
          GoRoute(
            path: '/item/:id',
            builder: (_, s) => Text('item:${s.pathParameters['id']}'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            itemRepositoryProvider.overrideWithValue(repo),
            categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
            analysisServiceProvider.overrideWithValue(analysis),
            imagePickerServiceProvider.overrideWithValue(
              FakeImagePickerService(),
            ),
            imageProcessorProvider.overrideWithValue(FakeImageProcessor()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('mo-man-chup'));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets(
      'dùng lại nhận dạng cũ: ghi chú + nút "Nhận dạng lại"; câu trả lời cũ được điền sẵn',
      (tester) async {
        await pumpCapture(tester);
        expect(find.text('Trầu bà'), findsOneWidget);
        expect(
          find.textContaining('Dùng lại nhận dạng của lần trước'),
          findsOneWidget,
        );
        expect(find.text('Nhận dạng lại'), findsOneWidget);
        expect(find.text('Nhận dạng'), findsNothing);
        // Câu trả lời của lần trước được chép sang lượt mới (mục câu hỏi đang gập).
        await tester.scrollUntilVisible(
          find.textContaining('Đã trả lời'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.textContaining('Đã trả lời 1/'), findsOneWidget);
      },
    );

    testWidgets(
      'phân tích xong: quay về màn Hồ sơ bên dưới (không chồng thêm màn mới)',
      (tester) async {
        await pumpCapture(tester);
        await tester.tap(find.text('Phân tích'));
        await tester.pumpAndSettle();
        expect(find.text('mo-man-chup'), findsOneWidget);
        expect(find.textContaining('item:'), findsNothing);
      },
    );

    testWidgets(
      'lượt kiểm tra đầu (không phải kiểm tra lại): nút vẫn là "Nhận dạng", xong thì thay bằng màn Hồ sơ',
      (tester) async {
        repo.items['i1'] = Item(
          id: 'i1',
          title: 'Cây',
          categoryId: 'c1',
          notes: '',
          tags: const [],
          isFavorite: false,
          latestCheckId: 'rc',
          searchText: '',
          createdAt: 1,
          updatedAt: 1,
        );
        await pumpCapture(tester);
        expect(find.text('Nhận dạng'), findsOneWidget);
        expect(find.textContaining('Dùng lại nhận dạng'), findsNothing);
        await tester.tap(find.text('Phân tích'));
        await tester.pumpAndSettle();
        expect(find.text('item:i1'), findsOneWidget);
      },
    );
  });
}

/// Giả lập màn Run: xong ngay và trả itemId cho màn Chụp.
class _PopWithItem extends StatefulWidget {
  const _PopWithItem();

  @override
  State<_PopWithItem> createState() => _PopWithItemState();
}

class _PopWithItemState extends State<_PopWithItem> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop('i1');
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('run'));
}
