import 'package:appraisal_app/core/router/app_router.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/data/report_service.dart';
import 'package:appraisal_app/features/report/pdf_printer.dart';
import 'package:appraisal_app/features/report/report_providers.dart';
import 'package:appraisal_app/features/report/report_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/m4_fakes.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

void main() {
  late FakeReportService report;
  late FakePdfPrinter printer;
  late FakeShareService share;

  List<Override> overrides() => [
    reportServiceProvider.overrideWithValue(report),
    pdfPrinterProvider.overrideWithValue(printer as PdfPrinter),
    shareServiceProvider.overrideWithValue(share),
  ];

  void small(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> pump(WidgetTester tester, {String? initialCheckId}) async {
    small(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          home: ReportScreen(itemId: 'item1', initialCheckId: initialCheckId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    report = FakeReportService();
    printer = FakePdfPrinter();
    share = FakeShareService();
  });

  testWidgets(
    'hiện xem trước PDF, nút Chia sẻ và Lưu / In; mặc định lượt mới nhất (360×640)',
    (tester) async {
      await pump(tester);
      expect(find.text('Báo cáo PDF'), findsOneWidget);
      expect(find.textContaining('PREVIEW'), findsOneWidget);
      expect(find.byKey(const Key('report_share_button')), findsOneWidget);
      expect(find.byKey(const Key('report_print_button')), findsOneWidget);
      expect(report.built, ['c2']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('chọn lượt đang xem từ màn Hồ sơ (initialCheckId)', (
    tester,
  ) async {
    await pump(tester, initialCheckId: 'c1');
    expect(report.built, ['c1']);
  });

  testWidgets('initialCheckId không còn hợp lệ → dùng lượt mới nhất', (
    tester,
  ) async {
    await pump(tester, initialCheckId: 'da-xoa');
    expect(report.built, ['c2']);
  });

  testWidgets('Chia sẻ: ghi file tạm rồi gọi ShareService với mime pdf', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('report_share_button')));
    await tester.pumpAndSettle();
    expect(share.calls, hasLength(1));
    expect(share.calls.single.mimeType, 'application/pdf');
    expect(share.calls.single.path, endsWith('bao-cao-giamdinh-20261205.pdf'));
    expect(share.calls.single.subject, 'Báo cáo Giám Định AI');
  });

  testWidgets('Chia sẻ lỗi → thông báo thân thiện, nút dùng lại được', (
    tester,
  ) async {
    await pump(tester);
    share.error = Exception('boom');
    await tester.tap(find.byKey(const Key('report_share_button')));
    await tester.pumpAndSettle();
    expect(
      find.text('Không chia sẻ được báo cáo. Hãy thử lại.'),
      findsOneWidget,
    );
    expect(find.textContaining('boom'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('report_share_button')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('Lưu / In gọi hộp thoại in với tên file', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('report_print_button')));
    await tester.pumpAndSettle();
    expect(printer.printed, ['bao-cao-giamdinh-20261205.pdf']);
  });

  testWidgets('đổi lượt trong danh sách → dựng lại báo cáo cho lượt đó', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('(mới nhất)').last);
    await tester.pumpAndSettle();
    // Chọn mục thứ hai (lượt cũ).
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    final items = find.byType(DropdownMenuItem<String>);
    await tester.tap(items.last);
    await tester.pumpAndSettle();
    expect(report.built.last, 'c1');
  });

  testWidgets('chỉ 1 lượt → không hiện ô chọn lượt', (tester) async {
    report.options = const [
      ReportCheckOption(checkId: 'c1', createdAt: 1790000000000),
    ];
    await pump(tester);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(report.built, ['c1']);
  });

  testWidgets(
    'chưa có lượt nào xong → trạng thái trống, không có nút chia sẻ',
    (tester) async {
      report.options = const [];
      await pump(tester);
      expect(find.textContaining('chưa có kết quả phân tích'), findsOneWidget);
      expect(find.byKey(const Key('report_share_button')), findsNothing);
    },
  );

  testWidgets('đang tạo: hiện tiến trình; nút Chia sẻ bị khoá', (tester) async {
    small(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...overrides(),
          reportPdfProvider.overrideWith(
            (ref, key) => Future<ReportPdf>.delayed(
              const Duration(seconds: 5),
              () => throw StateError('x'),
            ),
          ),
        ],
        child: const MaterialApp(home: ReportScreen(itemId: 'item1')),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Đang tạo báo cáo…'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('report_share_button')))
          .onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('tạo PDF lỗi → thông báo + Thử lại hoạt động', (tester) async {
    report.failGenerateTimes = 1;
    await pump(tester);
    expect(find.text('Không tạo được báo cáo.'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.textContaining('PREVIEW'), findsOneWidget);
    expect(report.generated, 2);
  });

  testWidgets('tải danh sách lượt lỗi → thông báo + Thử lại', (tester) async {
    report.optionsError = StateError('db lỗi');
    await pump(tester);
    expect(find.text('Không mở được báo cáo.'), findsOneWidget);
    report.optionsError = null;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.textContaining('PREVIEW'), findsOneWidget);
  });

  testWidgets(
    'route /item/:id/report?check=… mở màn Báo cáo (không còn placeholder)',
    (tester) async {
      small(tester);
      SharedPreferences.setMockInitialValues({});
      final router = buildRouter(
        initialLocation: AppRoutes.report('item1', checkId: 'c1'),
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overrides(),
            itemRepositoryProvider.overrideWithValue(FakeItemRepository()),
            secureKeyStoreProvider.overrideWithValue(MemoryKeyStore()),
            categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Báo cáo PDF'), findsOneWidget);
      expect(report.built, ['c1']);
      expect(find.text('Xuất báo cáo PDF.'), findsNothing);
    },
  );
}
