import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/item/item_screen.dart';
import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/analysis_result.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/check_photo.dart';
import 'package:appraisal_app/models/identify_result.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

IdentifyResult identify({bool dangerous = false}) => IdentifyResult(
  isAnalyzable: true,
  categoryId: 'x',
  name: 'Tên rất dài của đối tượng được nhận dạng để thử tràn chữ trên màn hình nhỏ',
  scientificName: 'Species longissimus nominis',
  variety: 'Giống đặc biệt',
  keyFeatures: const ['lá xẻ to', 'thân leo', 'rễ khí sinh'],
  identifyConfidence: 85,
  possiblyDangerous: dangerous,
);

FakeItemRepository seed({
  required String categoryId,
  required AnalysisResult result,
  IdentifyResult? id,
  List<String> notes = const [],
  CheckState state = CheckState.done,
  bool withPhoto = true,
}) {
  final repo = FakeItemRepository();
  repo.items['i1'] = Item(
    id: 'i1',
    title: 'Hồ sơ thử',
    categoryId: categoryId,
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
    state: state,
    contextAnswers: const {},
    identifyJson: id?.toJson(),
    resultJson: state == CheckState.done ? result.toJson() : null,
    policyNotes: notes,
    createdAt: 1,
    updatedAt: 1,
  );
  if (withPhoto) {
    repo.photos['c1'] = [
      CheckPhoto(
        id: 'p1',
        checkId: 'c1',
        fileName: 'p1.jpg',
        width: 10,
        height: 10,
        quality: ImageQuality.unknown,
        sortOrder: 0,
        createdAt: 1,
      ),
    ];
  }
  return repo;
}

AnalysisResult baseResult({
  HealthModule? health,
  CareModule? care,
  int confidence = 85,
}) => AnalysisResult(
  summary: 'Tóm tắt kết quả',
  confidence: confidence,
  missingInfo: const ['Ảnh rễ'],
  recommendations: const ['Tưới đều'],
  health: health,
  care: care,
  photoIds: const ['p1'],
);

void main() {
  Future<void> pump(
    WidgetTester tester,
    FakeItemRepository repo, {
    Size size = const Size(360, 640),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const ItemScreen(itemId: 'i1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  const urgentHealth = HealthModule(
    status: HealthStatus.critical,
    urgency: Urgency.urgent,
    issues: [
      HealthIssue(
        name: 'Khó thở nặng',
        evidence: 'Thở há miệng',
        likelyCauses: ['bệnh hô hấp'],
        severity: Severity.high,
        photoIndex: 1,
      ),
    ],
    actions: [
      HealthAction(text: 'Đến thú y ngay', priority: ActionPriority.now),
    ],
  );

  testWidgets(
    'khẩn cấp: banner ở đầu kết quả + miễn trừ "không thay thế thú y"',
    (tester) async {
      await pump(
        tester,
        seed(
          categoryId: 'animal',
          result: baseResult(health: urgentHealth),
          id: identify(),
          notes: const ['Bạn báo khó thở nên nâng mức khẩn cấp.'],
        ),
      );
      expect(find.text('Cần xử lý khẩn cấp'), findsOneWidget);
      // Banner nằm trên thẻ Tóm tắt.
      expect(
        tester.getTopLeft(find.text('Cần xử lý khẩn cấp')).dy,
        lessThan(tester.getTopLeft(find.text('Tóm tắt')).dy),
      );
      expect(
        find.textContaining('không thay thế bác sĩ thú y'),
        findsOneWidget,
      );
      expect(find.textContaining('ăn, uống hay làm thuốc'), findsNothing);
      expect(find.text('Khẩn cấp'), findsOneWidget); // chip mức khẩn cấp
      expect(find.textContaining('Độ tin cậy: Cao (85)'), findsOneWidget);
      expect(find.textContaining('nâng mức khẩn cấp'), findsOneWidget);
      expect(find.text('Xem ảnh 1'), findsOneWidget);
      expect(find.text('Miễn trừ trách nhiệm'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cây: miễn trừ có cảnh báo ăn/uống/làm thuốc, không nhắc thú y', (
    tester,
  ) async {
    await pump(
      tester,
      seed(
        categoryId: 'plant',
        result: baseResult(
          health: const HealthModule(
            status: HealthStatus.healthy,
            urgency: Urgency.none,
          ),
        ),
        id: identify(),
      ),
    );
    expect(find.textContaining('ăn, uống hay làm thuốc'), findsOneWidget);
    expect(find.textContaining('bác sĩ thú y'), findsNothing);
    expect(find.text('Cần xử lý khẩn cấp'), findsNothing);
  });

  for (final category in ['clothing', 'other']) {
    testWidgets('$category: chỉ có miễn trừ chung', (tester) async {
      await pump(
        tester,
        seed(categoryId: category, result: baseResult(), id: identify()),
      );
      expect(find.text('Miễn trừ trách nhiệm'), findsOneWidget);
      expect(find.textContaining('chỉ mang tính tham khảo'), findsOneWidget);
      expect(find.textContaining('bác sĩ thú y'), findsNothing);
      expect(find.textContaining('ăn, uống hay làm thuốc'), findsNothing);
    });
  }

  testWidgets('possiblyDangerous: banner nguy hiểm kể cả khi không khẩn cấp', (
    tester,
  ) async {
    await pump(
      tester,
      seed(
        categoryId: 'animal',
        result: baseResult(
          care: const CareModule(warnings: ['Tránh để trẻ em lại gần']),
        ),
        id: identify(dangerous: true),
      ),
    );
    expect(find.text('Có thể nguy hiểm'), findsOneWidget);
    expect(find.text('Tránh để trẻ em lại gần'), findsOneWidget);
    expect(find.text('Cần xử lý khẩn cấp'), findsNothing);
  });

  testWidgets('xác thực + tình trạng hiển thị chữ + biểu tượng', (
    tester,
  ) async {
    await pump(
      tester,
      seed(
        categoryId: 'clothing',
        id: identify(),
        result: AnalysisResult(
          summary: 'Áo có vẻ thật',
          confidence: 30,
          condition: const ConditionModule(
            grade: ConditionGrade.b,
            description: 'Tốt',
            defects: [ConditionDefect(text: 'Sờn nhẹ cổ áo', photoIndex: 1)],
          ),
          authenticity: const AuthenticityModule(
            verdict: AuthVerdict.suspicious,
            checkpoints: [
              Checkpoint(name: 'Mác cổ', result: CheckpointResult.fail),
            ],
            redFlags: ['Font chữ sai'],
          ),
          photoIds: const ['p1'],
        ),
      ),
    );
    expect(find.text('Hạng B'), findsWidgets);
    expect(find.text(AuthVerdict.suspicious.label), findsOneWidget);
    expect(find.text('Không đạt'), findsOneWidget);
    expect(find.text('Font chữ sai'), findsOneWidget);
    expect(find.textContaining('Độ tin cậy: Thấp (30)'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsWidgets);
  });

  for (final scale in [1.0, 1.5]) {
    testWidgets('360x640, chữ x$scale, nội dung dài: không tràn', (
      tester,
    ) async {
      const long =
          'Nội dung rất dài tiếng Việt có dấu để kiểm tra việc xuống dòng trên màn hình nhỏ '
          'mà không bị tràn layout ở bất kỳ thẻ nào của kết quả phân tích';
      await pump(
        tester,
        seed(
          categoryId: 'animal',
          id: identify(dangerous: true),
          notes: const [long],
          result: AnalysisResult(
            summary: long,
            confidence: 55,
            missingInfo: const [long],
            recommendations: const [long],
            health: HealthModule(
              status: HealthStatus.unhealthy,
              urgency: Urgency.soon,
              issues: [
                HealthIssue(
                  name: long,
                  evidence: long,
                  likelyCauses: const [long],
                  severity: Severity.medium,
                  photoIndex: 1,
                ),
              ],
              actions: [
                HealthAction(text: long, priority: ActionPriority.soon),
              ],
            ),
            care: const CareModule(tips: [long], warnings: [long]),
            photoIds: const ['p1'],
          ),
        ),
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Miễn trừ trách nhiệm'), findsOneWidget);
    });
  }

  testWidgets('Dark Mode dựng được', (tester) async {
    final repo = seed(
      categoryId: 'plant',
      result: baseResult(),
      id: identify(),
    );
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const ItemScreen(itemId: 'i1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('chưa có kết quả (check lỗi): hướng dẫn mở màn chụp', (
    tester,
  ) async {
    await pump(
      tester,
      seed(categoryId: 'plant', result: baseResult(), state: CheckState.failed),
    );
    expect(find.textContaining('chưa có kết quả'), findsOneWidget);
    expect(find.text('Mở màn chụp'), findsOneWidget);
  });

  testWidgets('hồ sơ không tồn tại: lỗi có Thử lại', (tester) async {
    await pump(tester, FakeItemRepository());
    expect(find.textContaining('Không tìm thấy hồ sơ'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
  });

  testWidgets('kết quả đã lưu bị hỏng: thông báo tiếng Việt, không crash', (
    tester,
  ) async {
    final repo = seed(categoryId: 'plant', result: baseResult());
    repo.checks['c1'] = Check(
      id: 'c1',
      itemId: 'i1',
      state: CheckState.done,
      contextAnswers: const {},
      resultJson: const {'confidence': 5},
      createdAt: 1,
      updatedAt: 1,
    );
    await pump(tester, repo);
    expect(find.textContaining('bị hỏng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('yêu thích và xoá có xác nhận', (tester) async {
    final repo = seed(
      categoryId: 'plant',
      result: baseResult(),
      id: identify(),
    );
    await pump(tester, repo);
    await tester.tap(find.byTooltip('Thao tác khác'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.text('Xoá hồ sơ?'), findsOneWidget);
    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    expect(repo.deleted, isEmpty);
  });
}
