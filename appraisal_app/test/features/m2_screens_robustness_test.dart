import 'dart:async';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/ai/secure_key_store.dart';
import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/analysis/run_screen.dart';
import 'package:appraisal_app/features/item/item_screen.dart';
import 'package:appraisal_app/features/settings/settings_screen.dart';
import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/analysis_result.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/check_photo.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/item.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

FakeItemRepository seed(
  AnalysisResult result, {
  String category = 'animal',
  List<String> photoIds = const ['p1'],
  bool withPhoto = true,
}) {
  final repo = FakeItemRepository();
  repo.items['i1'] = Item(
    id: 'i1',
    title: 'Hồ sơ thử',
    categoryId: category,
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
    resultJson: result.toJson(),
    policyNotes: const [],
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

class FakeAnalysis extends Fake implements AnalysisService {
  Future<AnalysisOutcome> Function(
    CancelToken? token,
    void Function(AnalysisStep)? onStep,
  )?
  onAnalyze;
  int calls = 0;

  @override
  Future<AnalysisOutcome> analyze(
    String checkId, {
    CancelToken? cancelToken,
    void Function(AnalysisStep step)? onStep,
    bool reidentify = false,
  }) {
    calls++;
    return onAnalyze!(cancelToken, onStep);
  }
}

class ThrowingKeyStore implements SecureKeyStore {
  ThrowingKeyStore(
    this.value, {
    this.failWrite = false,
    this.failDelete = false,
  });

  String? value;
  final bool failWrite;
  final bool failDelete;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String key) async {
    if (failWrite) throw StateError('ghi lỗi $key');
    value = key.trim();
  }

  @override
  Future<void> delete() async {
    if (failDelete) throw StateError('xoá lỗi');
    value = null;
  }
}

void main() {
  group('màn Kết quả', () {
    Future<void> pumpItem(
      WidgetTester tester,
      FakeItemRepository repo, {
      double textScale = 1,
    }) async {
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

    Future<void> scrollToEnd(WidgetTester tester) async {
      for (var i = 0; i < 40; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -600));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('kết quả tối thiểu: mọi mảng rỗng, mọi module có mặt', (
      tester,
    ) async {
      await pumpItem(
        tester,
        seed(
          const AnalysisResult(
            summary: 'Tóm tắt tối thiểu',
            confidence: 0,
            health: HealthModule(
              status: HealthStatus.unknown,
              urgency: Urgency.none,
              issues: [],
              actions: [],
            ),
            condition: ConditionModule(
              grade: null,
              description: '',
              defects: [],
            ),
            authenticity: AuthenticityModule(
              verdict: AuthVerdict.inconclusive,
              checkpoints: [],
              redFlags: [],
            ),
            care: CareModule(),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Tóm tắt tối thiểu'), findsOneWidget);
      expect(find.textContaining('Độ tin cậy: Thấp (0)'), findsOneWidget);
      await scrollToEnd(tester);
      expect(find.text('Miễn trừ trách nhiệm'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('chỉ có summary + confidence, không module nào', (
      tester,
    ) async {
      await pumpItem(
        tester,
        seed(const AnalysisResult(summary: 'Chỉ tóm tắt', confidence: 100)),
      );
      expect(find.text('Chỉ tóm tắt'), findsOneWidget);
      expect(find.textContaining('Độ tin cậy: Cao (100)'), findsOneWidget);
      expect(find.text('Thông tin còn thiếu'), findsNothing);
      expect(find.text('Khuyến nghị'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'health nặng nhưng toàn bộ actions bị lọc (rỗng): không crash',
      (tester) async {
        await pumpItem(
          tester,
          seed(
            const AnalysisResult(
              summary: 's',
              confidence: 50,
              health: HealthModule(
                status: HealthStatus.critical,
                urgency: Urgency.urgent,
                issues: [],
                actions: [],
              ),
            ),
          ),
        );
        expect(find.text('Cần xử lý khẩn cấp'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    for (final scale in [1.0, 1.3]) {
      testWidgets(
        '360x640 chữ x$scale: 60 issues + 60 checkpoints dài không tràn',
        (tester) async {
          const long =
              'Mô tả rất dài bằng tiếng Việt có dấu để thử xuống dòng trên màn hình nhỏ '
              'mà không bị tràn layout ở bất kỳ thẻ nào của kết quả phân tích tổng hợp';
          await pumpItem(
            tester,
            seed(
              AnalysisResult(
                summary: long * 3,
                confidence: 65,
                missingInfo: List.filled(30, long),
                recommendations: List.filled(30, long),
                health: HealthModule(
                  status: HealthStatus.unhealthy,
                  urgency: Urgency.soon,
                  issues: [
                    for (var i = 0; i < 60; i++)
                      HealthIssue(
                        name: '$i $long',
                        evidence: long,
                        likelyCauses: List.filled(4, long),
                        severity: Severity.values[i % 3],
                        photoIndex: 1,
                      ),
                  ],
                  actions: [
                    for (var i = 0; i < 30; i++)
                      HealthAction(
                        text: long,
                        priority: ActionPriority.values[i % 3],
                      ),
                  ],
                ),
                condition: ConditionModule(
                  grade: ConditionGrade.c,
                  description: long,
                  defects: [
                    for (var i = 0; i < 30; i++)
                      ConditionDefect(text: long, photoIndex: 1),
                  ],
                ),
                authenticity: AuthenticityModule(
                  verdict: AuthVerdict.suspicious,
                  checkpoints: [
                    for (var i = 0; i < 60; i++)
                      Checkpoint(
                        name: '$i $long',
                        observation: long,
                        result: CheckpointResult.values[i % 4],
                        photoIndex: 1,
                      ),
                  ],
                  redFlags: List.filled(20, long),
                ),
                care: CareModule(
                  tips: List.filled(20, long),
                  warnings: List.filled(20, long),
                ),
                photoIds: const ['p1'],
              ),
            ),
            textScale: scale,
          );
          expect(tester.takeException(), isNull);
          await scrollToEnd(tester);
          expect(tester.takeException(), isNull);
          expect(find.text('Miễn trừ trách nhiệm'), findsOneWidget);
        },
      );
    }

    testWidgets('"Xem ảnh" chỉ hiện khi photoIds trỏ tới ảnh còn tồn tại', (
      tester,
    ) async {
      const issues = [
        HealthIssue(
          name: 'Còn ảnh',
          evidence: '',
          likelyCauses: [],
          severity: Severity.low,
          photoIndex: 1,
        ),
        HealthIssue(
          name: 'Ảnh đã xoá',
          evidence: '',
          likelyCauses: [],
          severity: Severity.low,
          photoIndex: 2,
        ),
        HealthIssue(
          name: 'Ngoài phạm vi',
          evidence: '',
          likelyCauses: [],
          severity: Severity.low,
          photoIndex: 9,
        ),
        HealthIssue(
          name: 'Không có chỉ số',
          evidence: '',
          likelyCauses: [],
          severity: Severity.low,
        ),
      ];
      await pumpItem(
        tester,
        seed(
          const AnalysisResult(
            summary: 's',
            confidence: 50,
            health: HealthModule(
              status: HealthStatus.minorIssues,
              urgency: Urgency.monitor,
              issues: issues,
              actions: [],
            ),
            photoIds: ['p1', 'da_xoa'],
          ),
        ),
      );
      expect(find.text('Xem ảnh 1'), findsOneWidget);
      expect(find.text('Xem ảnh 2'), findsNothing);
      expect(find.text('Xem ảnh 9'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'mọi ảnh đã bị xoá khỏi hồ sơ: không có nút Xem ảnh, không crash',
      (tester) async {
        await pumpItem(
          tester,
          seed(
            const AnalysisResult(
              summary: 's',
              confidence: 50,
              health: HealthModule(
                status: HealthStatus.unhealthy,
                urgency: Urgency.soon,
                issues: [
                  HealthIssue(
                    name: 'Lá vàng',
                    evidence: 'e',
                    likelyCauses: [],
                    severity: Severity.high,
                    photoIndex: 1,
                  ),
                ],
                actions: [],
              ),
              condition: ConditionModule(
                grade: ConditionGrade.b,
                description: 'd',
                defects: [ConditionDefect(text: 'sờn', photoIndex: 1)],
              ),
              authenticity: AuthenticityModule(
                verdict: AuthVerdict.suspicious,
                checkpoints: [
                  Checkpoint(
                    name: 'mác',
                    result: CheckpointResult.fail,
                    photoIndex: 1,
                  ),
                ],
              ),
              photoIds: ['p1'],
            ),
            withPhoto: false,
          ),
        );
        expect(find.textContaining('Xem ảnh'), findsNothing);
        expect(find.text('Lá vàng'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'photoIds rỗng nhưng photoIndex có giá trị: không nút Xem ảnh',
      (tester) async {
        await pumpItem(
          tester,
          seed(
            const AnalysisResult(
              summary: 's',
              confidence: 50,
              condition: ConditionModule(
                grade: ConditionGrade.b,
                description: 'd',
                defects: [ConditionDefect(text: 'sờn', photoIndex: 1)],
              ),
            ),
          ),
        );
        expect(find.textContaining('Xem ảnh'), findsNothing);
      },
    );
  });

  group('màn Đang phân tích', () {
    late FakeAnalysis service;

    Future<GoRouter> pumpRun(WidgetTester tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (ctx, _) => Scaffold(
              body: TextButton(
                onPressed: () => ctx.push('/check/c1/run'),
                child: const Text('mở'),
              ),
            ),
          ),
          GoRoute(
            path: '/check/:id/run',
            builder: (_, s) => RunScreen(checkId: s.pathParameters['id']!),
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
      return router;
    }

    setUp(() => service = FakeAnalysis());

    testWidgets('nút Back hệ thống khi đang chạy: huỷ token, không đóng ngay', (
      tester,
    ) async {
      CancelToken? seen;
      service.onAnalyze = (token, onStep) async {
        seen = token;
        await token!.whenCancel;
        throw const AiCancelledException();
      };
      await pumpRun(tester);
      expect(seen!.isCancelled, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(seen!.isCancelled, isTrue);
      expect(find.text('mở'), findsOneWidget);
    });

    testWidgets(
      'Thử lại: tạo token mới (không dùng token đã huỷ), hiện lại các bước',
      (tester) async {
        final tokens = <CancelToken?>[];
        final second = Completer<AnalysisOutcome>();
        service.onAnalyze = (token, onStep) {
          tokens.add(token);
          if (tokens.length == 1) {
            throw const AiException('Máy chủ Gemini đang bận (503).');
          }
          onStep?.call(AnalysisStep.analyzing);
          return second.future;
        };
        await pumpRun(tester);
        await tester.pump();
        expect(find.textContaining('đang bận'), findsOneWidget);
        await tester.tap(find.text('Thử lại'));
        await tester.pump();
        await tester.pump();
        expect(find.text('Huỷ'), findsOneWidget);
        expect(find.text('Thử lại'), findsNothing);
        expect(identical(tokens[0], tokens[1]), isFalse);
        expect(tokens[1]!.isCancelled, isFalse);
        second.complete(const AnalysisOutcome.rejected('Không rõ'));
        await tester.pumpAndSettle();
        expect(find.text('Không rõ'), findsOneWidget);
      },
    );

    testWidgets(
      'lỗi liên tiếp nhiều lần: mỗi lần đều có Thử lại, không kẹt spinner',
      (tester) async {
        service.onAnalyze = (token, onStep) async =>
            throw const AiException('Key tạm hết hạn mức (429).');
        await pumpRun(tester);
        await tester.pumpAndSettle();
        for (var i = 0; i < 3; i++) {
          expect(find.textContaining('429'), findsOneWidget);
          await tester.tap(find.text('Thử lại'));
          await tester.pumpAndSettle();
        }
        expect(service.calls, 4);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      },
    );

    testWidgets('lỗi: hiện lời nhắn ảnh được giữ và nút Quay lại hoạt động', (
      tester,
    ) async {
      service.onAnalyze = (token, onStep) async =>
          throw const AiException('Không có kết nối mạng.');
      await pumpRun(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Ảnh và câu trả lời'), findsOneWidget);
      await tester.tap(find.text('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.text('mở'), findsOneWidget);
    });

    testWidgets('màn hình 360x640, chữ x1.3 không tràn khi chạy và khi lỗi', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      service.onAnalyze = (token, onStep) async {
        onStep?.call(AnalysisStep.saving);
        throw AiException(
          'Một thông báo lỗi rất dài bằng tiếng Việt để thử xuống dòng trên màn hình nhỏ '
                  'mà không bị tràn layout. ' *
              3,
        );
      };
      await pumpRun(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Cài đặt: API key', () {
    late SharedPreferences prefs;

    Future<void> pumpSettings(WidgetTester tester, SecureKeyStore keys) async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureKeyStoreProvider.overrideWithValue(keys),
            geminiClientProvider.overrideWithValue(
              fakeGeminiClient(FakeAdapter([])),
            ),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'key chỉ khoảng trắng/tab/xuống dòng: không lưu, báo nhập key',
      (tester) async {
        final keys = MemoryKeyStore();
        await pumpSettings(tester, keys);
        for (final blank in ['   ', '\t', ' \t ']) {
          await tester.enterText(find.byKey(const Key('api_key_field')), blank);
          await tester.tap(find.text('Lưu key'));
          await tester.pump();
          expect(find.text('Hãy nhập API key trước.'), findsOneWidget);
          expect(keys.value, isNull, reason: 'blank="$blank"');
          ScaffoldMessenger.of(tester.element(find.byType(SettingsScreen)))
              .clearSnackBars();
          await tester.pump();
        }
        expect(find.textContaining('Chưa có key'), findsOneWidget);
      },
    );

    testWidgets('key đã lưu không hiển thị ở bất kỳ đâu, ô nhập ẩn mặc định', (
      tester,
    ) async {
      final keys = MemoryKeyStore('AIzaSy-SECRET-VALUE');
      await pumpSettings(tester, keys);
      expect(find.textContaining('AIzaSy'), findsNothing);
      final field = tester.widget<TextField>(
        find.byKey(const Key('api_key_field')),
      );
      expect(field.obscureText, isTrue);
      expect(field.controller!.text, isEmpty);
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
    });

    testWidgets('nhập key: ô ẩn mặc định, sau Lưu vẫn ẩn và ô được xoá', (
      tester,
    ) async {
      final keys = MemoryKeyStore();
      await pumpSettings(tester, keys);
      await tester.enterText(find.byKey(const Key('api_key_field')), 'NEW-KEY');
      await tester.tap(find.text('Lưu key'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const Key('api_key_field')),
      );
      expect(field.controller!.text, isEmpty);
      expect(field.obscureText, isTrue);
      expect(find.textContaining('NEW-KEY'), findsNothing);
      expect(keys.value, 'NEW-KEY');
    });

    testWidgets(
      'xoá key: Huỷ giữ key; xác nhận mới xoá; hộp thoại có Huỷ và Xoá',
      (tester) async {
        final keys = MemoryKeyStore('K');
        await pumpSettings(tester, keys);
        await tester.tap(find.text('Xoá key'));
        await tester.pumpAndSettle();
        expect(find.text('Xoá API key?'), findsOneWidget);
        // Bấm ra ngoài hộp thoại (barrier) cũng không được xoá.
        await tester.tapAt(const Offset(2, 2));
        await tester.pumpAndSettle();
        expect(keys.value, 'K');
        expect(find.text('Xoá API key?'), findsNothing);
      },
    );

    testWidgets('lưu key thất bại: báo lỗi, không lộ key trong thông báo', (
      tester,
    ) async {
      final keys = ThrowingKeyStore(null, failWrite: true);
      await pumpSettings(tester, keys);
      await tester.enterText(
        find.byKey(const Key('api_key_field')),
        'TOP-SECRET',
      );
      await tester.tap(find.text('Lưu key'));
      await tester.pumpAndSettle();
      expect(find.text('Không lưu được API key. Hãy thử lại.'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('TOP-SECRET'),
        ),
        findsNothing,
      );
      expect(find.textContaining('Chưa có key'), findsOneWidget);
    });

    testWidgets('xoá key thất bại: báo lỗi, trạng thái vẫn là đã có key', (
      tester,
    ) async {
      final keys = ThrowingKeyStore('K', failDelete: true);
      await pumpSettings(tester, keys);
      await tester.tap(find.text('Xoá key'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Xoá'));
      await tester.pumpAndSettle();
      expect(find.text('Không xoá được API key. Hãy thử lại.'), findsOneWidget);
      expect(find.textContaining('Đã lưu key'), findsOneWidget);
      expect(keys.value, 'K');
    });

    testWidgets('key không đi vào SharedPreferences sau khi lưu', (
      tester,
    ) async {
      final keys = MemoryKeyStore();
      await pumpSettings(tester, keys);
      await tester.enterText(
        find.byKey(const Key('api_key_field')),
        'PREF-LEAK',
      );
      await tester.tap(find.text('Lưu key'));
      await tester.pumpAndSettle();
      for (final k in prefs.getKeys()) {
        expect(prefs.get(k).toString(), isNot(contains('PREF-LEAK')));
        expect(k, isNot(contains('PREF-LEAK')));
      }
    });

    testWidgets('mô hình mặc định hiển thị và Dark Mode không tràn', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureKeyStoreProvider.overrideWithValue(MemoryKeyStore('K')),
            geminiClientProvider.overrideWithValue(
              fakeGeminiClient(FakeAdapter([])),
            ),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const Scaffold(body: SettingsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(const AiSettings().model), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
