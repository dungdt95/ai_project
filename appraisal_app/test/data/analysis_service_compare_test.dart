import 'dart:convert';
import 'dart:io';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/ai/prompts.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/ai_validators.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/price_estimate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/price_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';
import 'analysis_service_test.dart' show identifyJson, ok;

Map<String, Object?> plantResult({
  Object? comparison,
  String summary = 'Cây khoẻ',
}) => {
  'summary': summary,
  'confidence': 90,
  'missingInfo': <String>[],
  'recommendations': <String>[],
  'health': {
    'status': 'healthy',
    'urgency': 'none',
    'issues': <Object?>[],
    'actions': <Object?>[],
  },
  'care': {'tips': <String>[], 'warnings': <String>[]},
  'comparison': ?comparison,
};

void main() {
  late Database db;
  late Directory support;
  late ItemRepository repo;
  late PhotoStore store;
  late FakeClock clock;
  late FakeAdapter adapter;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('analysis_cmp_');
    store = PhotoStore(() async => support);
    clock = FakeClock(DateTime(2026, 1, 10, 9));
    repo = ItemRepository(db: db, photos: store, clock: clock);
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Future<void> addPhoto(String checkId, String? slot) => repo.addPhoto(
    checkId: checkId,
    slotId: slot,
    jpegBytes: ImageFixtures.jpg(
      ImageFixtures.checker(width: 800, height: 600),
    ),
    width: 800,
    height: 600,
    quality: ImageQuality.unknown,
  );

  AnalysisService build(List<FakeReply> replies, {bool withPrices = false}) {
    adapter = FakeAdapter(replies);
    final categories = CategoryRepository(
      () => File('assets/categories/categories.json').readAsString(),
    );
    final keys = MemoryKeyStore('KEY-SECRET');
    final onboarding = FakeOnboardingRepository(accepted: true);
    final prices = withPrices
        ? buildPriceService(repo: repo, adapter: adapter)
        : null;
    return AnalysisService(
      items: repo,
      photos: store,
      categories: categories,
      client: fakeGeminiClient(adapter),
      keys: keys,
      onboarding: onboarding,
      processor: const ImageProcessor(),
      settings: () => const AiSettings(model: 'gemini-test'),
      prices: prices,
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

  /// Lần 1 đã xong (cây, 2 ô bắt buộc) và trả [itemId, checkId].
  Future<(String, String)> firstCheck({
    List<String> slots = const ['whole', 'leaf_top'],
  }) async {
    final draft = await repo.createDraft('plant');
    final id = draft.check.id;
    await repo.updateContext(id, {'location': 'Ban công'});
    for (final s in slots) {
      await addPhoto(id, s);
    }
    final svc = build([
      ok(identifyJson()),
      ok(plantResult(summary: 'Lần 1: lá xanh')),
    ]);
    await svc.analyze(id);
    return (draft.item.id, id);
  }

  group('lần kiểm tra đầu', () {
    test(
      'không có check trước → không có comparison trong schema, prompt, ảnh',
      () async {
        final draft = await repo.createDraft('plant');
        for (final s in ['whole', 'leaf_top']) {
          await addPhoto(draft.check.id, s);
        }
        final svc = build([
          ok(identifyJson()),
          ok(plantResult(comparison: {'trend': 'same', 'notes': 'tự bịa'})),
        ]);
        await svc.analyze(draft.check.id);

        expect(
          (schemaOf(1)['properties']! as Map).containsKey('comparison'),
          isFalse,
        );
        expect(promptOf(1), isNot(contains('SO SÁNH VỚI LẦN KIỂM TRA TRƯỚC')));
        expect(imageCount(1), 2);
        final saved = (await repo.getCheck(draft.check.id))!;
        expect(parseAnalysis(saved.resultJson).comparison, isNull);
      },
    );
  });

  group('kiểm tra lại có so sánh', () {
    test('đúng 1 ảnh toàn cảnh cũ ở cuối, có nhãn ngày, prompt ghi rõ không tính vào photoIndex', () async {
      final (itemId, firstId) = await firstCheck();
      clock.advance(const Duration(days: 7));
      final recheck = await repo.startRecheck(itemId);
      for (final s in ['whole', 'leaf_top']) {
        await addPhoto(recheck.id, s);
      }
      final svc = build([
        ok(
          plantResult(
            comparison: {'trend': 'IMPROVED', 'notes': 'Lá xanh hơn'},
          ),
        ),
      ]);
      await svc.analyze(recheck.id); // dùng lại nhận dạng: chỉ 1 request

      expect(adapter.requests, hasLength(1));
      // 2 ảnh hiện tại + đúng 1 ảnh lần trước.
      expect(imageCount(0), 3);
      final p = promptOf(0);
      expect(p, contains('Ảnh 1: Toàn cây'));
      expect(p, contains('Ảnh 2: Lá – mặt trên'));
      expect(p, isNot(contains('Ảnh 3:')));
      expect(p, contains('Ảnh lần trước (ngày 10/01/2026)'));
      expect(p, contains('KHÔNG tính vào các ảnh hiện tại'));
      expect(p, contains('TUYỆT ĐỐI không dùng cho photoIndex'));
      expect(p, contains('Lần 1: lá xanh')); // tóm tắt kết quả trước
      // Schema có comparison (bắt buộc).
      final schema = schemaOf(0);
      expect((schema['properties']! as Map).containsKey('comparison'), isTrue);
      expect(schema['required'], contains('comparison'));

      final saved = (await repo.getCheck(recheck.id))!;
      final r = parseAnalysis(saved.resultJson);
      expect(r.comparison?.trend, ComparisonTrend.improved);
      expect(r.comparison?.notes, 'Lá xanh hơn');
      // photoIds chỉ gồm ảnh hiện tại (không có ảnh lần trước).
      expect(r.photoIds, hasLength(2));
      final prevPhotoIds = (await repo.photosOfCheck(firstId)).map((e) => e.id);
      expect(r.photoIds.any(prevPhotoIds.contains), isFalse);
      // photoIndex 3 (ảnh lần trước) không hợp lệ.
      expect(
        parseAnalysis({
          'summary': 's',
          'confidence': 1,
          'health': {
            'status': 'healthy',
            'urgency': 'none',
            'issues': [
              {
                'name': 'x',
                'evidence': '',
                'likelyCauses': [],
                'severity': 'low',
                'photoIndex': 3,
              },
            ],
            'actions': [],
          },
        }, photoCount: 2).health!.issues.single.photoIndex,
        isNull,
      );
    });

    test('ảnh lần trước không tính vào giới hạn 8 ảnh hiện tại', () async {
      final (itemId, _) = await firstCheck();
      clock.advance(const Duration(days: 1));
      final recheck = await repo.startRecheck(itemId);
      for (final s in [
        'whole',
        'leaf_top',
        'problem',
        'leaf_bottom',
        'stem',
        'soil',
        'roots',
      ]) {
        await addPhoto(recheck.id, s);
      }
      for (var i = 0; i < 3; i++) {
        await addPhoto(recheck.id, null); // 10 ảnh hiện tại
      }
      final svc = build([
        ok(plantResult(comparison: {'trend': 'same', 'notes': 'x'})),
      ]);
      await svc.analyze(recheck.id);

      expect(imageCount(0), AnalysisService.analyzePhotoLimit + 1);
      expect(promptOf(0), contains('Ảnh 8:'));
      expect(promptOf(0), isNot(contains('Ảnh 9:')));
    });

    test('check trước thiếu ảnh ô bắt buộc đầu tiên → so sánh bằng chữ, không có ảnh', () async {
      final draft = await repo.createDraft('plant');
      await addPhoto(draft.check.id, 'leaf_top'); // thiếu "whole"
      final first = build([ok(identifyJson()), ok(plantResult())]);
      await first.analyze(draft.check.id);
      clock.advance(const Duration(days: 2));
      final recheck = await repo.startRecheck(draft.item.id);
      await addPhoto(recheck.id, 'whole');
      final svc = build([
        ok(plantResult(comparison: {'trend': 'same', 'notes': 'x'})),
      ]);
      await svc.analyze(recheck.id);

      expect(imageCount(0), 1);
      expect(promptOf(0), contains('không kèm ảnh lần trước'));
      expect(promptOf(0), isNot(contains('"Ảnh lần trước')));
    });

    test('AI bỏ comparison: kết quả vẫn lưu (không có thẻ so sánh)', () async {
      final (itemId, _) = await firstCheck();
      clock.advance(const Duration(days: 1));
      final recheck = await repo.startRecheck(itemId);
      await addPhoto(recheck.id, 'whole');
      final svc = build([ok(plantResult())]);
      await svc.analyze(recheck.id);
      final saved = (await repo.getCheck(recheck.id))!;
      expect(saved.state, CheckState.done);
      expect(parseAnalysis(saved.resultJson).comparison, isNull);
    });

    test('so sánh với lần xong gần nhất, bỏ qua lần lỗi/nháp ở giữa', () async {
      final (itemId, _) = await firstCheck();
      clock.advance(const Duration(days: 1));
      final second = await repo.startRecheck(itemId);
      await addPhoto(second.id, 'whole');
      await build([ok(plantResult(summary: 'Lần 2: lá hơi vàng'))])
          .analyze(second.id);
      clock.advance(const Duration(days: 1));
      final third = await repo.startRecheck(itemId);
      await addPhoto(third.id, 'whole');
      await build([
        ok(plantResult(comparison: {'trend': 'same', 'notes': 'x'})),
      ]).analyze(third.id);
      expect(promptOf(0), contains('Lần 2: lá hơi vàng'));
      expect(promptOf(0), isNot(contains('Lần 1: lá xanh')));
    });

    test('prompt cập nhật promptVersion được lưu', () async {
      final (itemId, _) = await firstCheck();
      clock.advance(const Duration(days: 1));
      final recheck = await repo.startRecheck(itemId);
      await addPhoto(recheck.id, 'whole');
      await build([ok(plantResult())]).analyze(recheck.id);
      expect((await repo.getCheck(recheck.id))!.promptVersion, promptVersion);
      expect(promptVersion, '2026-12-05.2');
    });
  });

  group('bước ước giá', () {
    Future<String> clothingCheck({bool wantPrice = true}) async {
      final draft = await repo.createDraft('clothing');
      await repo.updateContext(draft.check.id, {
        'want_price': wantPrice,
        'check_authenticity': true,
      });
      for (final s in ['front', 'brand_tag', 'care_label']) {
        await addPhoto(draft.check.id, s);
      }
      return draft.check.id;
    }

    Map<String, Object?> clothingResult({
      String verdict = 'likely_authentic',
    }) => {
      'summary': 'Áo còn tốt',
      'confidence': 85,
      'missingInfo': <String>[],
      'recommendations': <String>[],
      'condition': {'grade': 'B', 'description': 'ok', 'defects': <Object?>[]},
      'authenticity': {
        'verdict': verdict,
        'checkpoints': [
          {'name': 'Mác', 'observation': 'rõ', 'result': 'pass'},
        ],
        'redFlags': <String>[],
      },
      'care': {'tips': <String>[], 'warnings': <String>[]},
    };

    test('chạy sau bước 2: onStep có pricing, lưu price_json', () async {
      final id = await clothingCheck();
      final svc = build([
        ok(identifyJson(category: 'clothing')),
        ok(clothingResult()),
        groundedReply(priceText(), [('https://shop.vn/a', 'Shop')]),
      ], withPrices: true);
      final steps = <AnalysisStep>[];
      final out = await svc.analyze(id, onStep: steps.add);

      expect(out.isRejected, isFalse);
      expect(steps.last, AnalysisStep.pricing);
      expect(
        steps,
        containsAllInOrder([AnalysisStep.saving, AnalysisStep.pricing]),
      );
      final check = (await repo.getCheck(id))!;
      expect(check.state, CheckState.done);
      final price = PriceEstimate.fromJson(check.priceJson);
      expect(price.grounded, isTrue);
      expect(price.low, 150000);
    });

    test('lỗi ở bước giá KHÔNG làm hỏng kết quả phân tích', () async {
      final id = await clothingCheck();
      final svc = build([
        ok(identifyJson(category: 'clothing')),
        ok(clothingResult()),
        FakeReply(500, '{}'), // bước giá lỗi máy chủ
      ], withPrices: true);
      final out = await svc.analyze(id);

      expect(out.isRejected, isFalse);
      expect(out.check?.state, CheckState.done);
      final check = (await repo.getCheck(id))!;
      expect(check.state, CheckState.done);
      expect(check.resultJson!['summary'], 'Áo còn tốt');
      expect(check.priceJson, isNull);
      final item = (await repo.getItem(check.itemId))!;
      expect(item.latestCheckId, id);
    });

    test('verdict likely_fake sau policy: kết quả giữ, giá "chưa đủ cơ sở", không hỏi AI giá', () async {
      final id = await clothingCheck();
      final svc = build([
        ok(identifyJson(category: 'clothing')),
        ok(clothingResult(verdict: 'likely_fake')),
      ], withPrices: true);
      await svc.analyze(id);
      expect(adapter.requests, hasLength(2));
      final price = PriceEstimate.fromJson(
        (await repo.getCheck(id))!.priceJson,
      );
      expect(price.skipReason, PriceSkipReason.likelyFake);
    });

    test('không bật price → không có bước giá', () async {
      final id = await clothingCheck(wantPrice: false);
      final svc = build([
        ok(identifyJson(category: 'clothing')),
        ok(clothingResult()),
      ], withPrices: true);
      final steps = <AnalysisStep>[];
      await svc.analyze(id, onStep: steps.add);
      expect(steps, isNot(contains(AnalysisStep.pricing)));
      expect(adapter.requests, hasLength(2));
      expect((await repo.getCheck(id))!.priceJson, isNull);
    });

    test('cây cảnh (dù có want_price) không ước giá', () async {
      final draft = await repo.createDraft('plant');
      await repo.updateContext(draft.check.id, {'want_price': true});
      await addPhoto(draft.check.id, 'whole');
      await addPhoto(draft.check.id, 'leaf_top');
      final svc = build([
        ok(identifyJson()),
        ok(plantResult()),
      ], withPrices: true);
      await svc.analyze(draft.check.id);
      expect(adapter.requests, hasLength(2));
    });
  });

  test('jsonEncode trong body không chứa API key', () async {
    final draft = await repo.createDraft('plant');
    await addPhoto(draft.check.id, 'whole');
    final svc = build([ok(identifyJson()), ok(plantResult())]);
    await svc.analyze(draft.check.id);
    for (final b in adapter.bodies) {
      expect(jsonEncode(b), isNot(contains('KEY-SECRET')));
    }
  });
}
