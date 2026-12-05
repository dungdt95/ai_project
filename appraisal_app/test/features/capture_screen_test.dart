import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/capture/capture_screen.dart';
import 'package:appraisal_app/core/image/image_picker_service.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

/// Cuộn danh sách (xây lười) tới khi [finder] hiện ra và nằm trên thanh nút dưới.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  late FakeItemRepository repo;
  late FakeImagePickerService picker;
  late String checkId;

  setUp(() async {
    repo = FakeItemRepository();
    picker = FakeImagePickerService();
    checkId = (await repo.createDraft('c1')).check.id;
  });

  Future<void> pump(WidgetTester tester, {ImageQuality? quality}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
          imagePickerServiceProvider.overrideWithValue(picker),
          imageProcessorProvider.overrideWithValue(
            FakeImageProcessor(quality: quality ?? ImageQuality.unknown),
          ),
        ],
        child: MaterialApp(home: CaptureScreen(checkId: checkId)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'render ô ảnh (bắt buộc có *), mẹo và nút Chụp/Thư viện từ danh mục',
    (tester) async {
      await pump(tester);
      expect(find.text('Danh mục c1'), findsOneWidget); // tiêu đề app bar
      expect(find.text('Ô 1 *'), findsOneWidget);
      expect(find.text('Ô 2'), findsOneWidget);
      expect(find.text('mẹo'), findsOneWidget);
      expect(find.text('Chụp'), findsNWidgets(2));
      expect(find.text('Thư viện'), findsNWidgets(2));
      expect(find.text('Thêm ảnh khác'), findsOneWidget);
      expect(find.text('Còn thiếu 1 ảnh bắt buộc (*)'), findsOneWidget);
      expect(find.text('Nhận dạng'), findsOneWidget);
      expect(find.text('Phân tích'), findsOneWidget);
    },
  );

  testWidgets('câu hỏi sinh từ JSON: gập/mở, 4 kiểu, tự lưu nháp', (
    tester,
  ) async {
    await pump(tester);
    await reveal(tester, find.text('Đã trả lời 0/4'));
    expect(find.text('Chọn'), findsNothing); // đang gập

    await tester.tap(find.byKey(const Key('questions_tile')));
    await tester.pumpAndSettle();
    expect(find.text('Chọn'), findsOneWidget);
    expect(find.text('Nhiều'), findsOneWidget);
    expect(find.text('Chữ'), findsOneWidget);
    expect(find.text('Có?'), findsOneWidget);

    await reveal(tester, find.widgetWithText(ChoiceChip, 'a'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'a'));
    await tester.pumpAndSettle();
    expect(repo.lastContext, {'q_choice': 'a'});

    await reveal(tester, find.widgetWithText(FilterChip, 'y'));
    await tester.tap(find.widgetWithText(FilterChip, 'x'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'y'));
    await tester.pumpAndSettle();
    expect(repo.lastContext!['q_multi'], ['x', 'y']);

    await reveal(tester, find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(repo.lastContext!['q_bool'], true);

    // Chạm lại lựa chọn đang chọn → bỏ trả lời.
    await reveal(tester, find.widgetWithText(ChoiceChip, 'a'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'a'));
    await tester.pumpAndSettle();
    expect(repo.lastContext!.containsKey('q_choice'), isFalse);

    // Ô chữ tự lưu sau khoảng trễ ngắn (debounce).
    await reveal(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'tưới 2 lần/tuần');
    await tester.pump(const Duration(seconds: 1));
    expect(repo.lastContext!['q_text'], 'tưới 2 lần/tuần');
  });

  testWidgets(
    'chụp ảnh vào ô: hiện xem trước, cảnh báo chất lượng, bớt "thiếu bắt buộc"',
    (tester) async {
      await pump(
        tester,
        quality: const ImageQuality(
          sharpness: 5,
          brightness: 100,
          overexposedRatio: 0,
          shortSide: 800,
          issues: [ImageIssue.blurry],
        ),
      );
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('slot_s1')),
          matching: find.text('Chụp'),
        ),
      );
      await tester.pumpAndSettle();

      expect(picker.calls, [PickSource.camera]);
      expect(repo.photos[checkId]!.single.slotId, 's1');
      expect(find.textContaining('Ảnh bị mờ'), findsOneWidget);
      expect(find.text('Chụp lại'), findsOneWidget);
      expect(find.text('Xoá'), findsOneWidget);
      expect(find.textContaining('Còn thiếu'), findsNothing);
    },
  );

  testWidgets('xoá ảnh cần xác nhận', (tester) async {
    await pump(tester);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('slot_s1')),
        matching: find.text('Thư viện'),
      ),
    );
    await tester.pumpAndSettle();
    expect(picker.calls, [PickSource.gallery]);

    await tester.tap(find.text('Xoá'));
    await tester.pumpAndSettle();
    expect(find.text('Xoá ảnh này?'), findsOneWidget);
    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    expect(repo.photos[checkId], hasLength(1));

    await tester.tap(find.text('Xoá'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xoá'));
    await tester.pumpAndSettle();
    expect(repo.photos[checkId], isEmpty);
  });

  testWidgets('người dùng huỷ chọn ảnh → không thay đổi gì', (tester) async {
    picker.result = null;
    await pump(tester);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('slot_s1')),
        matching: find.text('Chụp'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.photos[checkId], isNull);
    expect(find.text('Chụp'), findsNWidgets(2));
  });

  testWidgets('"Thêm ảnh khác" tạo ảnh không thuộc ô nào', (tester) async {
    await pump(tester);
    await reveal(tester, find.text('Thêm ảnh khác'));
    await tester.tap(find.text('Thêm ảnh khác'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn từ thư viện'));
    await tester.pumpAndSettle();
    expect(repo.photos[checkId]!.single.slotId, isNull);
    expect(find.text('Ảnh bổ sung'), findsOneWidget);
  });

  testWidgets(
    'chưa có ảnh: Nhận dạng / Phân tích nhắc thêm ảnh, không gọi AI',
    (tester) async {
      await pump(tester);
      await tester.tap(find.text('Phân tích'));
      await tester.pump();
      expect(find.textContaining('ít nhất một ảnh'), findsOneWidget);
      await tester.tap(find.text('Nhận dạng'));
      await tester.pump();
      expect(find.textContaining('ít nhất một ảnh'), findsOneWidget);
    },
  );

  testWidgets('lượt kiểm tra không tồn tại → lỗi có Thử lại', (tester) async {
    checkId = 'khong_co';
    await pump(tester);
    expect(find.textContaining('Không tìm thấy lượt kiểm tra'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
  });
}
