import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/ai_validators.dart';
import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';
import 'analysis_service_compare_test.dart' show plantResult;
import 'analysis_service_test.dart' show identifyJson, ok;

/// Chạy [onRequest] (có số thứ tự request) ngay trước khi trả phản hồi giả: để mô phỏng
/// dữ liệu đổi trong lúc AI đang xử lý.
class _HookAdapter extends FakeAdapter {
  _HookAdapter(super.replies, this.onRequest);

  final Future<void> Function(int index) onRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await onRequest(requests.length);
    return super.fetch(options, requestStream, cancelFuture);
  }
}

/// Ca biên của so sánh với lần kiểm tra trước (PLAN §4.8) bổ sung cho
/// `analysis_service_compare_test.dart`.
void main() {
  late Database db;
  late Directory support;
  late ItemRepository repo;
  late PhotoStore store;
  late FakeClock clock;
  late FakeAdapter adapter;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('analysis_cmp_edge_');
    store = PhotoStore(() async => support);
    clock = FakeClock(DateTime(2026, 1, 10, 9));
    repo = ItemRepository(db: db, photos: store, clock: clock);
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Future<String> addPhoto(String checkId, String? slot) async {
    final p = await repo.addPhoto(
      checkId: checkId,
      slotId: slot,
      jpegBytes: ImageFixtures.jpg(
        ImageFixtures.checker(width: 800, height: 600),
      ),
      width: 800,
      height: 600,
      quality: ImageQuality.unknown,
    );
    return p.id;
  }

  AnalysisService build(
    List<FakeReply> replies, {
    Future<void> Function(int index)? onRequest,
  }) {
    adapter = onRequest == null
        ? FakeAdapter(replies)
        : _HookAdapter(replies, onRequest);
    return AnalysisService(
      items: repo,
      photos: store,
      categories: CategoryRepository(
        () => File('assets/categories/categories.json').readAsString(),
      ),
      client: fakeGeminiClient(adapter),
      keys: MemoryKeyStore('KEY-SECRET'),
      onboarding: FakeOnboardingRepository(accepted: true),
      processor: const ImageProcessor(),
      settings: () => const AiSettings(model: 'gemini-test'),
    );
  }

  List<Object?> partsOf(int i) {
    final body = adapter.bodies[i]! as Map;
    return ((body['contents']! as List).first as Map)['parts']! as List;
  }

  String promptOf(int i) => (partsOf(i).first as Map)['text']! as String;
  int imageCount(int i) => partsOf(i).length - 1;
  Map<String, Object?> schemaOf(int i) =>
      (((adapter.bodies[i]! as Map)['generationConfig']!
                  as Map)['responseSchema']!
              as Map)
          .cast<String, Object?>();

  /// Lần 1 đã xong (đủ 2 ô bắt buộc); trả (itemId, checkId).
  Future<(String, String)> firstCheck() async {
    final draft = await repo.createDraft('plant');
    final id = draft.check.id;
    await repo.updateContext(id, {'location': 'Ban công'});
    await addPhoto(id, 'whole');
    await addPhoto(id, 'leaf_top');
    await build([
      ok(identifyJson()),
      ok(plantResult(summary: 'Lần 1: lá xanh')),
    ]).analyze(id);
    return (draft.item.id, id);
  }

  /// Lượt kiểm tra lại có 1 ảnh "toàn cây".
  Future<String> recheck(String itemId) async {
    clock.advance(const Duration(days: 5));
    final c = await repo.startRecheck(itemId);
    await addPhoto(c.id, 'whole');
    return c.id;
  }

  Map<String, Object?> comparison(String trend) => {
    'trend': trend,
    'notes': 'ghi chú',
  };

  group('dữ liệu lần trước thay đổi', () {
    test('lần trước bị xoá GIỮA LÚC đang phân tích: vẫn lưu kết quả, hồ sơ nhất quán', () async {
      final (itemId, firstId) = await firstCheck();
      final second = await recheck(itemId);
      final svc = build([
        ok(plantResult(comparison: comparison('same'))),
      ], onRequest: (_) => repo.deleteCheck(firstId));
      final out = await svc.analyze(second);

      expect(out.isRejected, isFalse);
      expect(await repo.getCheck(firstId), isNull);
      final saved = (await repo.getCheck(second))!;
      expect(saved.state, CheckState.done);
      final item = (await repo.getItem(itemId))!;
      expect(item.latestCheckId, second);
      expect(item.statusLabel, isNotNull);
      expect(await repo.checksOfItem(itemId), hasLength(1));
    });

    test('cả hồ sơ bị xoá giữa lúc phân tích: AiException tiếng Việt, không để lại dòng mồ côi', () async {
      final draft = await repo.createDraft('plant');
      await addPhoto(draft.check.id, 'whole');
      await addPhoto(draft.check.id, 'leaf_top');
      final svc = build(
        [ok(identifyJson()), ok(plantResult())],
        onRequest: (i) async {
          if (i == 1) await repo.deleteItem(draft.item.id);
        },
      );
      await expectLater(
        svc.analyze(draft.check.id),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'message',
            isNot(contains('Exception')),
          ),
        ),
      );
      expect(await repo.getItem(draft.item.id), isNull);
      expect(await db.query('checks'), isEmpty);
      expect(await db.query('check_photos'), isEmpty);
    });

    test(
      'file ảnh lần trước đã mất → so sánh bằng chữ, không có ảnh, không lỗi',
      () async {
        final (itemId, firstId) = await firstCheck();
        final cover = (await repo.photosOfCheck(firstId))
            .firstWhere((p) => p.slotId == 'whole');
        await (await store.fileFor(itemId, cover.fileName)).delete();
        final second = await recheck(itemId);
        await build([ok(plantResult(comparison: comparison('worse')))])
            .analyze(second);

        expect(imageCount(0), 1);
        expect(promptOf(0), contains('không kèm ảnh lần trước'));
        final saved = (await repo.getCheck(second))!;
        expect(saved.state, CheckState.done);
        expect(
          parseAnalysis(saved.resultJson).comparison?.trend,
          ComparisonTrend.worse,
        );
      },
    );

    test('file ảnh lần trước bị hỏng (không giải mã được) → bỏ ảnh, vẫn so sánh bằng chữ', () async {
      final (itemId, firstId) = await firstCheck();
      final cover = (await repo.photosOfCheck(firstId))
          .firstWhere((p) => p.slotId == 'whole');
      await (await store.fileFor(
        itemId,
        cover.fileName,
      )).writeAsBytes([1, 2, 3, 4]);
      final second = await recheck(itemId);
      await build([ok(plantResult(comparison: comparison('same')))])
          .analyze(second);
      expect(imageCount(0), 1);
      expect((await repo.getCheck(second))!.state, CheckState.done);
    });

    test('result_json lần trước không đọc được → bỏ so sánh (schema/prompt), vẫn phân tích; AI tự thêm comparison thì bị bỏ', () async {
      final (itemId, firstId) = await firstCheck();
      await db.update(
        'checks',
        {'result_json': '{"summary":5}'},
        where: 'id = ?',
        whereArgs: [firstId],
      );
      final second = await recheck(itemId);
      await build([ok(plantResult(comparison: comparison('improved')))])
          .analyze(second);

      expect(
        (schemaOf(0)['properties']! as Map).containsKey('comparison'),
        isFalse,
      );
      expect(promptOf(0), isNot(contains('SO SÁNH VỚI LẦN KIỂM TRA TRƯỚC')));
      expect(imageCount(0), 1);
      final saved = (await repo.getCheck(second))!;
      expect(saved.state, CheckState.done);
      expect(parseAnalysis(saved.resultJson).comparison, isNull);
    });

    test('hồ sơ chỉ có lượt lỗi/nháp trước đó (chưa từng xong) → coi như lần đầu, không comparison', () async {
      final draft = await repo.createDraft('plant');
      await addPhoto(draft.check.id, 'whole');
      await addPhoto(draft.check.id, 'leaf_top');
      await build([FakeReply(500, '{}')])
          .analyze(draft.check.id)
          .then((_) {}, onError: (_) {});
      expect((await repo.getCheck(draft.check.id))!.state, CheckState.failed);
      // Chạy lại chính lượt đó: không có lượt xong nào trước nó.
      await build([
        ok(identifyJson()),
        ok(plantResult(comparison: comparison('same'))),
      ]).analyze(draft.check.id);
      expect(
        (schemaOf(1)['properties']! as Map).containsKey('comparison'),
        isFalse,
      );
      expect(
        parseAnalysis((await repo.getCheck(draft.check.id))!.resultJson)
            .comparison,
        isNull,
      );
    });
  });

  group('photoIndex không bao giờ trỏ tới ảnh lần trước', () {
    test('AI trả photoIndex = 3 (đúng vị trí ảnh lần trước trong request) → null; photoIds chỉ ảnh hiện tại', () async {
      final (itemId, firstId) = await firstCheck();
      clock.advance(const Duration(days: 2));
      final second = await repo.startRecheck(itemId);
      final p1 = await addPhoto(second.id, 'whole');
      final p2 = await addPhoto(second.id, 'leaf_top');
      final result = plantResult(comparison: comparison('same'));
      result['health'] = {
        'status': 'minor_issues',
        'urgency': 'monitor',
        'issues': [
          for (final idx in [1, 2, 3, 0, -1])
            {
              'name': 'vấn đề $idx',
              'evidence': 'x',
              'likelyCauses': <String>[],
              'severity': 'low',
              'photoIndex': idx,
            },
        ],
        'actions': <Object?>[],
      };
      await build([ok(result)]).analyze(second.id);

      expect(imageCount(0), 3, reason: '2 ảnh hiện tại + 1 ảnh lần trước');
      final saved = parseAnalysis((await repo.getCheck(second.id))!.resultJson);
      expect(saved.photoIds, [p1, p2]);
      final idx = [for (final i in saved.health!.issues) i.photoIndex];
      expect(idx, [1, 2, null, null, null]);
      final prevIds = (await repo.photosOfCheck(firstId)).map((p) => p.id);
      for (final i in saved.health!.issues) {
        expect(prevIds, isNot(contains(saved.photoIdAt(i.photoIndex))));
      }
    });
  });

  group('xu hướng lạ / viết hoa', () {
    final cases = <Object?, ComparisonTrend>{
      'IMPROVED': ComparisonTrend.improved,
      ' Worse ': ComparisonTrend.worse,
      'Same': ComparisonTrend.same,
      'tốt lên': ComparisonTrend.unknown,
      'much-better': ComparisonTrend.unknown,
      '': ComparisonTrend.unknown,
      5: ComparisonTrend.unknown,
      null: ComparisonTrend.unknown,
    };
    cases.forEach((raw, expected) {
      test(
        'trend ${raw is String ? '"$raw"' : raw} → ${expected.name}',
        () async {
          final (itemId, _) = await firstCheck();
          final second = await recheck(itemId);
          await build([
            ok(plantResult(comparison: {'trend': raw, 'notes': 'x'})),
          ]).analyze(second);
          final saved = parseAnalysis(
            (await repo.getCheck(second))!.resultJson,
          );
          expect(saved.comparison?.trend, expected);
        },
      );
    });
  });
}
