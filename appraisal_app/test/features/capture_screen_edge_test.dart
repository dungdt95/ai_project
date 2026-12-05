import 'dart:async';
import 'dart:typed_data';

import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/capture/capture_screen.dart';
import 'package:appraisal_app/models/category.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

/// Danh mục "nặng": nhiều ô, tiêu đề/mẹo dài, nhiều câu hỏi với nhiều lựa chọn.
CategoryCatalog heavyCatalog() {
  final json = validCategoryJson(id: 'heavy');
  json['name'] = 'Cây cảnh nội thất nhiệt đới cao cấp nhập khẩu';
  json['slots'] = [
    for (var i = 0; i < 8; i++)
      {
        'id': 's$i',
        'title': 'Ảnh góc chụp số $i của toàn bộ cây cùng chậu và đế lót',
        'tip':
            'Đứng cách cây khoảng một mét rưỡi, chụp đủ sáng, '
            'không dùng đèn flash, lấy trọn cả tán lá và gốc cây.',
        'required': i < 5,
      },
  ];
  json['questions'] = [
    for (var i = 0; i < 4; i++)
      {
        'id': 'choice$i',
        'label':
            'Câu hỏi lựa chọn số $i rất dài để kiểm tra việc xuống dòng của nhãn?',
        'type': 'choice',
        'options': [for (var j = 0; j < 6; j++) 'Lựa chọn số $j khá dài dòng'],
      },
    for (var i = 0; i < 3; i++)
      {
        'id': 'multi$i',
        'label': 'Nhiều lựa chọn $i (có thể chọn nhiều đáp án khác nhau)',
        'type': 'multi',
        'options': [for (var j = 0; j < 8; j++) 'Triệu chứng số $j của lá'],
      },
    {
      'id': 'text0',
      'label': 'Mô tả thêm bằng chữ về hoàn cảnh chăm sóc cây hằng ngày',
      'type': 'text',
    },
    {
      'id': 'bool0',
      'label': 'Cây này có đang được nuôi chung với thú cưng trong nhà không?',
      'type': 'bool',
      'enablesModule': 'authenticity',
    },
  ];
  return CategoryCatalog.fromJson(catalogJson([json]));
}

class FailingProcessor extends ImageProcessor {
  FailingProcessor(this.error);

  final Object error;

  @override
  Future<ProcessedPhoto> processPickedPhoto(_) async => throw error;
}

void main() {
  late FakeItemRepository repo;
  late FakeImagePickerService picker;
  late String checkId;

  setUp(() => picker = FakeImagePickerService());

  Future<void> pump(
    WidgetTester tester, {
    String category = 'c1',
    CategoryCatalog? catalog,
    double textScale = 1,
    ImageProcessor? processor,
    ThemeData? theme,
  }) async {
    repo = FakeItemRepository();
    checkId = (await repo.createDraft(category)).check.id;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith(
            (ref) async => catalog ?? fakeCatalog(),
          ),
          imagePickerServiceProvider.overrideWithValue(picker),
          imageProcessorProvider.overrideWithValue(
            processor ?? FakeImageProcessor(),
          ),
        ],
        child: MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: CaptureScreen(checkId: checkId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> scrollThrough(WidgetTester tester) async {
    final list = find.byType(Scrollable).first;
    for (var i = 0; i < 60; i++) {
      await tester.drag(list, const Offset(0, -250));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'sau lần cuộn $i');
    }
  }

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('danh mục nhiều ô + nhiều câu hỏi ở 360x640, chữ x$scale: '
        'không tràn khi cuộn hết, kể cả khi mở câu hỏi', (tester) async {
      await pump(
        tester,
        category: 'heavy',
        catalog: heavyCatalog(),
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Còn thiếu 5 ảnh bắt buộc'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('questions_tile')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Câu hỏi bổ sung (tuỳ chọn)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Câu hỏi bổ sung (tuỳ chọn)'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await scrollThrough(tester);
    });
  }

  testWidgets('chữ x1.3: ảnh có đủ 4 cảnh báo chất lượng vẫn hiển thị gọn, '
      'thanh hành động dưới cùng không tràn', (tester) async {
    await pump(
      tester,
      category: 'heavy',
      catalog: heavyCatalog(),
      textScale: 1.3,
      processor: FakeImageProcessor(
        quality: const ImageQuality(
          sharpness: 1,
          brightness: 1,
          overexposedRatio: 1,
          shortSide: 100,
          issues: ImageIssue.values,
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      final capture = find.descendant(
        of: find.byKey(Key('slot_s$i')),
        matching: find.text('Chụp'),
      );
      await tester.scrollUntilVisible(
        capture,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(capture);
      await tester.pumpAndSettle();
      await tester.tap(capture);
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Ảnh bị mờ'), findsWidgets);
    expect(find.text('Nhận dạng'), findsOneWidget);
    expect(find.text('Phân tích'), findsOneWidget);
  });

  testWidgets('chủ đề tối (Dark Mode) dựng được không lỗi', (tester) async {
    await pump(tester, theme: ThemeData.dark());
    expect(tester.takeException(), isNull);
    expect(find.text('Ô 1 *'), findsOneWidget);
  });

  testWidgets('ảnh không đọc được → hiện thông báo tiếng Việt, ô quay về '
      'trạng thái chưa có ảnh (không kẹt xoay)', (tester) async {
    await pump(
      tester,
      processor: FailingProcessor(
        const ImageProcessingException(
          'Không đọc được ảnh. Hãy thử chọn ảnh khác.',
        ),
      ),
    );
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('slot_s1')),
        matching: find.text('Chụp'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Không đọc được ảnh. Hãy thử chọn ảnh khác.'),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Đang xử lý ảnh…'), findsNothing);
    expect(find.text('Chụp'), findsNWidgets(2));
    expect(repo.photos[checkId], isNull);
  });

  testWidgets('lỗi bất ngờ khi lưu ảnh → thông báo chung, có thể thử lại', (
    tester,
  ) async {
    await pump(tester, processor: FailingProcessor(StateError('x')));
    final capture = find.descendant(
      of: find.byKey(const Key('slot_s1')),
      matching: find.text('Chụp'),
    );
    await tester.tap(capture);
    await tester.pumpAndSettle();
    expect(find.text('Không lưu được ảnh. Hãy thử lại.'), findsOneWidget);
    await tester.tap(capture);
    await tester.pumpAndSettle();
    expect(find.text('Không lưu được ảnh. Hãy thử lại.'), findsOneWidget);
    expect(picker.calls, hasLength(2));
  });

  testWidgets('đang xử lý ảnh: ô hiện "Đang xử lý ảnh…" thay cho nút', (
    tester,
  ) async {
    final processor = GatedFakeProcessor();
    await pump(tester, processor: processor);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('slot_s1')),
        matching: find.text('Chụp'),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Đang xử lý ảnh…'), findsOneWidget);
    expect(
      find.text('Chụp'),
      findsOneWidget,
      reason: 'ô còn lại không bị khoá',
    );
    processor.release();
    await tester.pumpAndSettle();
    expect(find.text('Đang xử lý ảnh…'), findsNothing);
    expect(repo.photos[checkId], hasLength(1));
  });

  testWidgets('bỏ chọn hết câu "nhiều lựa chọn" → số câu đã trả lời giảm về 0 '
      'và nháp lưu rỗng', (tester) async {
    await pump(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('questions_tile')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Câu hỏi bổ sung (tuỳ chọn)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Câu hỏi bổ sung (tuỳ chọn)'));
    await tester.pumpAndSettle();
    final x = find.widgetWithText(FilterChip, 'x');
    await tester.scrollUntilVisible(
      x,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(x);
    await tester.pumpAndSettle();
    await tester.tap(x);
    await tester.pumpAndSettle();
    expect(repo.lastContext, {
      'q_multi': ['x'],
    });
    await tester.tap(x);
    await tester.pumpAndSettle();
    expect(repo.lastContext, isEmpty);
  });
}

/// Bộ xử lý giữ ảnh lại cho tới khi gọi [release].
class GatedFakeProcessor extends FakeImageProcessor {
  final Completer<void> _gate = Completer<void>();

  void release() => _gate.complete();

  @override
  Future<ProcessedPhoto> processPickedPhoto(Uint8List raw) async {
    await _gate.future;
    return super.processPickedPhoto(raw);
  }
}
