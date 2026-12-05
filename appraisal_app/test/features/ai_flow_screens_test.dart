import 'dart:typed_data';

import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/analysis/run_screen.dart';
import 'package:appraisal_app/features/capture/capture_screen.dart';
import 'package:appraisal_app/features/home/home_screen.dart';
import 'package:appraisal_app/models/identify_result.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

class FakeAnalysis extends Fake implements AnalysisService {
  AiReadiness ready = AiReadiness.ready;
  IdentifyOutcome Function()? onIdentify;
  Future<AnalysisOutcome> Function(
    String checkId,
    CancelToken? token,
    void Function(AnalysisStep)? onStep,
  )?
  onAnalyze;
  int identifyCalls = 0;

  @override
  Future<AiReadiness> readiness() async => ready;

  @override
  Future<IdentifyOutcome> identify(
    String checkId, {
    CancelToken? cancelToken,
    void Function(AnalysisStep step)? onStep,
  }) async {
    identifyCalls++;
    return onIdentify!();
  }

  @override
  Future<AnalysisOutcome> analyze(
    String checkId, {
    CancelToken? cancelToken,
    void Function(AnalysisStep step)? onStep,
    bool reidentify = false,
  }) => onAnalyze!(checkId, cancelToken, onStep);
}

class CategoryRepo extends FakeItemRepository {
  String? changedTo;

  @override
  Future<void> changeCategory(String itemId, String categoryId) async {
    changedTo = categoryId;
  }
}

class BrokenRepo extends FakeItemRepository {
  @override
  Future<List<ItemSummary>> listItems([
    ItemFilter filter = const ItemFilter(),
  ]) async => deleted.contains('bad')
      ? const []
      : [ItemSummary.broken(itemId: 'bad', message: 'Dữ liệu hỏng')];
}

IdentifyResult identifyResult({
  String category = 'c1',
  bool dangerous = false,
  List<SuggestedShot> shots = const [],
}) => IdentifyResult(
  isAnalyzable: true,
  categoryId: category,
  name: 'Trầu bà',
  identifyConfidence: 90,
  possiblyDangerous: dangerous,
  suggestedShots: shots,
);

void main() {
  late CategoryRepo repo;
  late FakeAnalysis service;
  late String checkId;
  late GoRouter router;

  setUp(() async {
    repo = CategoryRepo();
    service = FakeAnalysis();
    checkId = (await repo.createDraft('c1')).check.id;
  });

  Future<void> pumpCapture(
    WidgetTester tester, {
    bool withPhoto = true,
    String slot = 's1',
  }) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (withPhoto) {
      await repo.addPhoto(
        checkId: checkId,
        slotId: slot,
        jpegBytes: Uint8List(0),
        width: 1,
        height: 1,
        quality: ImageQuality.unknown,
      );
    }
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => CaptureScreen(checkId: checkId),
        ),
        GoRoute(
          path: '/settings',
          builder: (_, _) => const Text('settings-page'),
        ),
        GoRoute(
          path: '/check/:id/run',
          builder: (_, s) => Text('run:${s.pathParameters['id']}'),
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
          analysisServiceProvider.overrideWithValue(service),
          imagePickerServiceProvider.overrideWithValue(
            FakeImagePickerService(),
          ),
          imageProcessorProvider.overrideWithValue(FakeImageProcessor()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('màn Chụp + AI', () {
    testWidgets('thiếu key: Nhận dạng mở hộp thoại dẫn sang Cài đặt', (
      tester,
    ) async {
      service.ready = AiReadiness.missingKey;
      await pumpCapture(tester);
      await tester.tap(find.text('Nhận dạng'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có API key'), findsOneWidget);
      await tester.tap(find.text('Mở Cài đặt'));
      await tester.pumpAndSettle();
      expect(find.text('settings-page'), findsOneWidget);
      expect(service.identifyCalls, 0);
    });

    testWidgets('nhận dạng khác danh mục → hỏi đổi; đồng ý thì đổi', (
      tester,
    ) async {
      service.onIdentify = () =>
          IdentifyOutcome.done(identifyResult(category: 'c2'));
      await pumpCapture(tester);
      await tester.tap(find.text('Nhận dạng'));
      await tester.pumpAndSettle();
      expect(find.text('Đổi danh mục?'), findsOneWidget);
      await tester.tap(find.text('Giữ nguyên'));
      await tester.pumpAndSettle();
      expect(repo.changedTo, isNull);

      await tester.tap(find.text('Nhận dạng'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Đổi sang'));
      await tester.pumpAndSettle();
      expect(repo.changedTo, 'c2');
    });

    testWidgets('cùng danh mục: không hỏi; có banner nguy hiểm + ô đề xuất', (
      tester,
    ) async {
      service.onIdentify = () => IdentifyOutcome.done(
        identifyResult(
          dangerous: true,
          shots: const [SuggestedShot(title: 'Mặt dưới lá', reason: 'xem sâu')],
        ),
      );
      await pumpCapture(tester);
      await tester.tap(find.text('Nhận dạng'));
      await tester.pumpAndSettle();
      expect(find.text('Đổi danh mục?'), findsNothing);
      expect(find.text('Có thể nguy hiểm'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Mặt dưới lá (AI gợi ý)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Mặt dưới lá (AI gợi ý)'), findsOneWidget);
    });

    testWidgets('ảnh không phân tích được: hiện lý do', (tester) async {
      service.onIdentify = () =>
          const IdentifyOutcome.rejected('Ảnh là giấy tờ tuỳ thân');
      await pumpCapture(tester);
      await tester.tap(find.text('Nhận dạng'));
      await tester.pumpAndSettle();
      expect(find.text('Không nhận dạng được'), findsOneWidget);
      expect(find.text('Ảnh là giấy tờ tuỳ thân'), findsOneWidget);
    });

    testWidgets('lỗi AI hiện thông báo tiếng Việt, không mất ảnh', (
      tester,
    ) async {
      service.onIdentify = () => throw const AiException('Key tạm hết hạn mức');
      await pumpCapture(tester);
      await tester.tap(find.text('Nhận dạng'));
      await tester.pumpAndSettle();
      expect(find.text('Key tạm hết hạn mức'), findsOneWidget);
      expect(repo.photos[checkId], hasLength(1));
    });

    testWidgets('Phân tích thiếu ô bắt buộc: xác nhận rồi sang màn chạy', (
      tester,
    ) async {
      await pumpCapture(tester, slot: 's2');
      await tester.tap(find.text('Phân tích'));
      await tester.pumpAndSettle();
      expect(find.text('Thiếu ảnh bắt buộc'), findsOneWidget);
      await tester.tap(find.text('Vẫn phân tích'));
      await tester.pumpAndSettle();
      expect(find.text('run:$checkId'), findsOneWidget);
    });

    testWidgets('Phân tích thiếu ô: chọn "Chụp thêm" thì không chạy', (
      tester,
    ) async {
      await pumpCapture(tester, slot: 's2');
      await tester.tap(find.text('Phân tích'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chụp thêm'));
      await tester.pumpAndSettle();
      expect(find.textContaining('run:'), findsNothing);
    });
  });

  group('màn Đang phân tích', () {
    Future<void> pumpRun(WidgetTester tester) async {
      router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (ctx, _) => Scaffold(
              body: TextButton(
                onPressed: () => ctx.push('/check/$checkId/run'),
                child: const Text('mở'),
              ),
            ),
          ),
          GoRoute(
            path: '/check/:id/run',
            builder: (_, s) => RunScreen(checkId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: '/settings',
            builder: (_, _) => const Text('settings-page'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [analysisServiceProvider.overrideWithValue(service)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.tap(find.text('mở'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('hiện các bước và nút Huỷ; huỷ thì quay lại', (tester) async {
      service.onAnalyze = (id, token, onStep) async {
        onStep?.call(AnalysisStep.identifying);
        await token!.whenCancel;
        throw const AiCancelledException();
      };
      await pumpRun(tester);
      expect(find.text('Nén ảnh'), findsOneWidget);
      expect(find.text('Nhận dạng'), findsOneWidget);
      expect(find.text('Phân tích'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();
      expect(find.text('mở'), findsOneWidget);
    });

    testWidgets(
      'lỗi: thông báo + Thử lại chạy lại + Quay lại; ảnh còn nguyên',
      (tester) async {
        var calls = 0;
        service.onAnalyze = (id, token, onStep) async {
          calls++;
          if (calls == 1) {
            throw const AiException('Máy chủ Gemini đang bận (503).');
          }
          return AnalysisOutcome.rejected('Không có đối tượng rõ');
        };
        await pumpRun(tester);
        await tester.pumpAndSettle();
        expect(find.textContaining('đang bận'), findsOneWidget);
        expect(find.textContaining('giữ nguyên'), findsOneWidget);
        await tester.tap(find.text('Thử lại'));
        await tester.pumpAndSettle();
        expect(calls, 2);
        expect(find.text('Không phân tích được ảnh này'), findsOneWidget);
        expect(find.text('Không có đối tượng rõ'), findsOneWidget);
        await tester.tap(find.text('Quay lại'));
        await tester.pumpAndSettle();
        expect(find.text('mở'), findsOneWidget);
      },
    );

    testWidgets('thiếu key: nút Mở Cài đặt', (tester) async {
      service.onAnalyze = (id, token, onStep) async =>
          throw const MissingApiKeyException();
      await pumpRun(tester);
      await tester.pumpAndSettle();
      expect(find.text('Thử lại'), findsNothing);
      await tester.tap(find.text('Mở Cài đặt'));
      await tester.pumpAndSettle();
      expect(find.text('settings-page'), findsOneWidget);
    });

    testWidgets('thành công: đóng màn và trả itemId', (tester) async {
      final check = repo.checks[checkId]!;
      service.onAnalyze = (id, token, onStep) async =>
          AnalysisOutcome.done(check);
      await pumpRun(tester);
      await tester.pumpAndSettle();
      expect(find.text('mở'), findsOneWidget);
    });

    testWidgets('lỗi bất ngờ vẫn ra thông báo tiếng Việt', (tester) async {
      service.onAnalyze = (id, token, onStep) async => throw StateError('x');
      await pumpRun(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Đã xảy ra lỗi'), findsOneWidget);
    });
  });

  group('hồ sơ lỗi dữ liệu trên màn Hồ sơ', () {
    testWidgets('thẻ "Hồ sơ bị lỗi dữ liệu" chỉ cho xoá, có xác nhận', (
      tester,
    ) async {
      final broken = BrokenRepo();
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            itemRepositoryProvider.overrideWithValue(broken),
            categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
          ],
          child: const MaterialApp(home: Scaffold(body: HomeScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hồ sơ bị lỗi dữ liệu'), findsOneWidget);
      await tester.tap(find.text('Xoá'));
      await tester.pumpAndSettle();
      expect(find.text('Xoá hồ sơ?'), findsOneWidget);
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();
      expect(broken.deleted, isEmpty);
      await tester.tap(find.text('Xoá'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Xoá'));
      await tester.pumpAndSettle();
      expect(broken.deleted, ['bad']);
      expect(find.text('Hồ sơ bị lỗi dữ liệu'), findsNothing);
    });
  });
}
