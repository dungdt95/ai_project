import 'dart:io';

import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/data/price_service.dart';
import 'package:appraisal_app/models/category.dart';
import 'package:appraisal_app/models/price_estimate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/price_fixtures.dart';
import '../helpers/test_data.dart';

void main() {
  late Database db;
  late Directory support;
  late ItemRepository repo;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('price_svc_');
    repo = ItemRepository(db: db, photos: PhotoStore(() async => support));
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Map<String, Object?> bodyOf(FakeAdapter a, int i) =>
      (a.bodies[i]! as Map).cast<String, Object?>();

  String promptOf(FakeAdapter a, int i) {
    final parts =
        ((bodyOf(a, i)['contents']! as List).first as Map)['parts']! as List;
    return (parts.first as Map)['text']! as String;
  }

  group('ước giá có nguồn (google_search)', () {
    test(
      'grounded OK: gửi tool, lưu price_json, nguồn từ groundingChunks',
      () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([
          groundedReply('Ước tính: ${priceText()}', [
            ('https://shop.vn/a', 'Shop A'),
            ('https://shop.vn/a', 'Trùng'),
          ]),
        ]);
        final svc = buildPriceService(repo: repo, adapter: adapter);

        final e = await svc.estimate(checkId);

        expect(e.low, 150000);
        expect(e.high, 250000);
        expect(e.grounded, isTrue);
        expect(e.sources, hasLength(1)); // nguồn trùng bị gộp
        expect(e.sources.single.title, 'Shop A');
        expect(adapter.requests, hasLength(1));
        expect(bodyOf(adapter, 0)['tools'], [
          {'google_search': <String, Object?>{}},
        ]);
        // Không dùng responseSchema cùng google_search.
        final cfg = bodyOf(adapter, 0)['generationConfig']! as Map;
        expect(cfg.containsKey('responseSchema'), isFalse);
        expect(promptOf(adapter, 0), contains('Áo khoác bomber'));
        expect(promptOf(adapter, 0), contains('VND'));

        final saved = (await repo.getCheck(checkId))!.priceJson!;
        final back = PriceEstimate.fromJson(saved);
        expect(back.grounded, isTrue);
        expect(back.sources.single.uri, 'https://shop.vn/a');
        expect(adapter.requests.first.headers['x-goog-api-key'], 'KEY-SECRET');
      },
    );

    test('chỉ nhận nguồn http/https', () async {
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([
        groundedReply(priceText(), [
          ('javascript:alert(1)', 'xấu'),
          ('file:///etc/passwd', 'xấu'),
          ('https://ok.vn/x', 'Tốt'),
        ]),
      ]);
      final e = await buildPriceService(
        repo: repo,
        adapter: adapter,
      ).estimate(checkId);
      expect(e.sources.map((s) => s.uri), ['https://ok.vn/x']);
    });

    test(
      'tool chạy được nhưng không có nguồn → grounded=false (nhãn không nguồn)',
      () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([FakeReply.text(priceText())]);
        final e = await buildPriceService(
          repo: repo,
          adapter: adapter,
        ).estimate(checkId);
        expect(e.grounded, isFalse);
        expect(e.sources, isEmpty);
      },
    );
  });

  group('dự phòng khi grounding lỗi', () {
    for (final status in [429, 400]) {
      test('HTTP $status → gọi lại KHÔNG có tool, grounded=false', () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([
          FakeReply(status, '{"error":{"message":"quota"}}'),
          FakeReply.text(priceText(low: 100000, high: 180000)),
        ]);
        final e = await buildPriceService(
          repo: repo,
          adapter: adapter,
        ).estimate(checkId);

        expect(adapter.requests, hasLength(2));
        expect(bodyOf(adapter, 0).containsKey('tools'), isTrue);
        expect(bodyOf(adapter, 1).containsKey('tools'), isFalse);
        expect(e.grounded, isFalse);
        expect(e.sources, isEmpty);
        expect(e.low, 100000);
        final saved = PriceEstimate.fromJson(
          (await repo.getCheck(checkId))!.priceJson,
        );
        expect(saved.grounded, isFalse);
      });
    }

    test('dự phòng cũng 429 → AiException, không lưu price_json', () async {
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([FakeReply(429, '{}'), FakeReply(429, '{}')]);
      await expectLater(
        buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
        throwsA(isA<AiException>()),
      );
      expect((await repo.getCheck(checkId))!.priceJson, isNull);
    });

    test('lỗi khác (401 / 500) không dự phòng', () async {
      for (final status in [401, 500]) {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([FakeReply(status, '{}')]);
        await expectLater(
          buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
          throwsA(isA<AiException>()),
        );
        expect(adapter.requests, hasLength(1));
      }
    });

    test('JSON giá hỏng được thử lại đúng 1 lần rồi báo lỗi', () async {
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([
        FakeReply.text('Tôi không chắc'),
        FakeReply.text('vẫn không có'),
      ]);
      await expectLater(
        buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'message',
            contains('chưa đúng định dạng'),
          ),
        ),
      );
      expect(adapter.requests, hasLength(2));
    });

    test('JSON giá hỏng rồi đúng → thành công ở lần thử lại', () async {
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([
        FakeReply.text('rác'),
        FakeReply.text(priceText()),
      ]);
      final e = await buildPriceService(
        repo: repo,
        adapter: adapter,
      ).estimate(checkId);
      expect(e.low, 150000);
      expect(adapter.requests, hasLength(2));
    });
  });

  group('không ước giá', () {
    test('likely_fake → "chưa đủ cơ sở", không gọi AI', () async {
      final checkId = await seedDoneClothing(repo, verdict: 'likely_fake');
      final adapter = FakeAdapter([FakeReply.text(priceText())]);
      final e = await buildPriceService(
        repo: repo,
        adapter: adapter,
      ).estimate(checkId);
      expect(e.isInsufficient, isTrue);
      expect(e.skipReason, PriceSkipReason.likelyFake);
      expect(adapter.requests, isEmpty);
      final saved = PriceEstimate.fromJson(
        (await repo.getCheck(checkId))!.priceJson,
      );
      expect(saved.isInsufficient, isTrue);
    });

    test('identifyConfidence < 50 → không ước; đúng 50 thì ước', () async {
      final low = await seedDoneClothing(repo, identifyConfidence: 49);
      final adapter = FakeAdapter([FakeReply.text(priceText())]);
      final svc = buildPriceService(repo: repo, adapter: adapter);
      final e = await svc.estimate(low);
      expect(e.skipReason, PriceSkipReason.lowConfidence);
      expect(adapter.requests, isEmpty);

      final edge = await seedDoneClothing(repo, identifyConfidence: 50);
      expect((await svc.estimate(edge)).isInsufficient, isFalse);
      expect(adapter.requests, hasLength(1));
    });

    test(
      'không bật price (want_price=false) → AiException, không gọi AI',
      () async {
        final checkId = await seedDoneClothing(repo, wantPrice: false);
        final adapter = FakeAdapter([FakeReply.text(priceText())]);
        await expectLater(
          buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
          throwsA(isA<AiException>()),
        );
        expect(adapter.requests, isEmpty);
      },
    );

    test('danh mục không phải quần áo → không áp dụng', () async {
      final draft = await repo.createDraft('plant');
      await repo.updateContext(draft.check.id, {'want_price': true});
      final adapter = FakeAdapter([FakeReply.text(priceText())]);
      await expectLater(
        buildPriceService(
          repo: repo,
          adapter: adapter,
        ).estimate(draft.check.id),
        throwsA(isA<AiException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('lượt chưa phân tích xong → AiException', () async {
      final draft = await repo.createDraft('clothing');
      await repo.updateContext(draft.check.id, {'want_price': true});
      await expectLater(
        buildPriceService(
          repo: repo,
          adapter: FakeAdapter([FakeReply.text(priceText())]),
        ).estimate(draft.check.id),
        throwsA(isA<AiException>()),
      );
    });

    test('chưa có API key → MissingApiKeyException', () async {
      final checkId = await seedDoneClothing(repo);
      await expectLater(
        buildPriceService(
          repo: repo,
          adapter: FakeAdapter([FakeReply.text(priceText())]),
          keys: MemoryKeyStore(),
        ).estimate(checkId),
        throwsA(isA<MissingApiKeyException>()),
      );
    });
  });

  group('prompt', () {
    test(
      'đơn vị theo cài đặt và có giá mua / nơi mua khi người dùng khai',
      () async {
        final checkId = await seedDoneClothing(
          repo,
          extraAnswers: {'where_bought': 'Chợ Đồng Xuân'},
        );
        final itemId = (await repo.getCheck(checkId))!.itemId;
        await repo.setPurchase(itemId, price: 200000, currency: 'VND');
        final adapter = FakeAdapter([FakeReply.text(priceText())]);
        await buildPriceService(
          repo: repo,
          adapter: adapter,
          currency: 'USD',
        ).estimate(checkId);
        final p = promptOf(adapter, 0);
        expect(p, contains('đơn vị USD'));
        expect(p, contains('Chợ Đồng Xuân'));
        expect(p, contains('200.000'));
      },
    );
  });

  group('appliesTo', () {
    test('chỉ clothing + bật price', () {
      final clothing = Category.fromJson({
        'id': 'clothing',
        'name': 'Quần áo',
        'modules': ['identify'],
        'optionalModules': ['price'],
        'slots': [
          {'id': 'a', 'title': 'A', 'required': true},
        ],
        'questions': [
          {
            'id': 'want_price',
            'label': '?',
            'type': 'bool',
            'enablesModule': 'price',
          },
        ],
      });
      expect(PriceService.appliesTo(clothing, {'want_price': true}), isTrue);
      expect(PriceService.appliesTo(clothing, {'want_price': false}), isFalse);
      expect(PriceService.appliesTo(clothing, const {}), isFalse);
      expect(
        PriceService.appliesTo(fakeCategory(id: 'plant'), {'q_bool': true}),
        isFalse,
      );
    });
  });
}
