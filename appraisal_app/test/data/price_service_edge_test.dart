import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/ai_access.dart';
import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/data/price_service.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/price_estimate.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/price_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';
import 'analysis_service_test.dart' show identifyJson, ok;

/// Adapter ném lỗi Dio theo loại (timeout...) và đếm số request.
class _ThrowingAdapter implements HttpClientAdapter {
  _ThrowingAdapter(this.type);

  final DioExceptionType type;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    throw DioException(requestOptions: options, type: type);
  }

  @override
  void close({bool force = false}) {}
}

/// Ước giá: đếm request, fallback, lỗi nối tiếp và thử lại sau khi check đã `done`.
void main() {
  late Database db;
  late Directory support;
  late ItemRepository repo;
  late PhotoStore store;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('price_edge_');
    store = PhotoStore(() async => support);
    repo = ItemRepository(db: db, photos: store);
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  bool hasTools(FakeAdapter a, int i) =>
      (a.bodies[i]! as Map).containsKey('tools');

  List<bool> toolFlags(FakeAdapter a) => [
    for (var i = 0; i < a.requests.length; i++) hasTools(a, i),
  ];

  group('đếm request khi grounding lỗi', () {
    test('429 → dự phòng; dự phòng trả giá hỏng 2 lần → đúng 3 request, lỗi, không lưu giá', () async {
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([
        FakeReply(429, '{}'),
        FakeReply.text('không có giá'),
        FakeReply.text('vẫn không'),
      ]);
      await expectLater(
        buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
        throwsA(isA<AiException>()),
      );
      expect(toolFlags(adapter), [true, false, false]);
      expect((await repo.getCheck(checkId))!.priceJson, isNull);
    });

    test(
      '429 rồi dự phòng cũng 429 → đúng 2 request, không vòng lặp',
      () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([FakeReply(429, '{}')]);
        await expectLater(
          buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
          throwsA(
            isA<AiException>().having((e) => e.statusCode, 'statusCode', 429),
          ),
        );
        expect(toolFlags(adapter), [true, false]);
      },
    );

    test(
      '400 → dự phòng đúng một lần; dự phòng 400 → lỗi, 2 request',
      () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([FakeReply(400, '{}')]);
        await expectLater(
          buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
          throwsA(isA<AiException>()),
        );
        expect(toolFlags(adapter), [true, false]);
      },
    );

    test('grounded trả giá hỏng rồi 429 ở lần thử lại → lỗi 429, KHÔNG chuyển sang dự phòng', () async {
      // Hành vi hiện tại: thử lại JSON hỏng chạy cùng chế độ (có tool); lần đó mà
      // 429 thì AiException báo người dùng, không có vòng dự phòng thứ hai.
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([
        FakeReply.text('rác'),
        FakeReply(429, '{}'),
      ]);
      await expectLater(
        buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
        throwsA(isA<AiException>()),
      );
      expect(toolFlags(adapter), [true, true]);
    });
  });

  group('lỗi không dự phòng', () {
    test('503 liên tiếp: GeminiClient tự thử lại 1 lần (2 request có tool), rồi báo lỗi, không dự phòng', () async {
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([FakeReply(503, '{}')]);
      await expectLater(
        buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'message',
            contains('bận'),
          ),
        ),
      );
      expect(toolFlags(adapter), [true, true]);
      expect((await repo.getCheck(checkId))!.priceJson, isNull);
    });

    test('503 rồi thành công → giá có nguồn, 2 request', () async {
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([
        FakeReply(503, '{}'),
        groundedReply(priceText(), [('https://shop.vn/a', 'Shop')]),
      ]);
      final e = await buildPriceService(
        repo: repo,
        adapter: adapter,
      ).estimate(checkId);
      expect(e.grounded, isTrue);
      expect(adapter.requests, hasLength(2));
    });

    for (final status in [401, 403, 404, 500, 502]) {
      test('HTTP $status → 1 request, không dự phòng', () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([FakeReply(status, '{}')]);
        await expectLater(
          buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
          throwsA(isA<AiException>()),
        );
        expect(adapter.requests, hasLength(1));
      });
    }

    for (final type in [
      DioExceptionType.receiveTimeout,
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
    ]) {
      test(
        'timeout ($type) → thông báo "quá chậm", 1 request, không lưu giá',
        () async {
          final checkId = await seedDoneClothing(repo);
          final adapter = _ThrowingAdapter(type);
          final dio = GeminiClient.createDio()..httpClientAdapter = adapter;
          final svc = PriceService(
            items: repo,
            categories: CategoryRepository(
              () => File('assets/categories/categories.json').readAsString(),
            ),
            client: GeminiClient(dio, delay: (_) async {}),
            access: AiAccess(
              keys: MemoryKeyStore('KEY-SECRET'),
              onboarding: FakeOnboardingRepository(accepted: true),
            ),
            settings: () => const AiSettings(model: 'gemini-test'),
            currency: () => 'VND',
          );
          await expectLater(
            svc.estimate(checkId),
            throwsA(
              isA<AiException>().having(
                (e) => e.message,
                'message',
                contains('quá chậm'),
              ),
            ),
          );
          expect(adapter.requests, hasLength(1));
          expect((await repo.getCheck(checkId))!.priceJson, isNull);
        },
      );
    }

    test('mất mạng → thông báo mạng, 1 request', () async {
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([const FakeReply.network()]);
      await expectLater(
        buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'message',
            contains('kết nối mạng'),
          ),
        ),
      );
      expect(adapter.requests, hasLength(1));
    });

    test(
      'đã huỷ trước khi gọi → AiCancelledException, không lưu giá',
      () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([FakeReply.text(priceText())]);
        final token = CancelToken()..cancel();
        await expectLater(
          buildPriceService(
            repo: repo,
            adapter: adapter,
          ).estimate(checkId, cancelToken: token),
          throwsA(isA<AiCancelledException>()),
        );
        expect((await repo.getCheck(checkId))!.priceJson, isNull);
      },
    );

    test(
      'phản hồi bị chặn (blockReason) → AiException, không dự phòng',
      () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([
          FakeReply(
            200,
            jsonEncode({
              'promptFeedback': {'blockReason': 'SAFETY'},
            }),
          ),
        ]);
        await expectLater(
          buildPriceService(repo: repo, adapter: adapter).estimate(checkId),
          throwsA(isA<AiException>()),
        );
        expect(adapter.requests, hasLength(1));
      },
    );
  });

  group('nguồn tham khảo', () {
    test('scheme nguy hiểm / thiếu host bị loại, scheme viết hoa + khoảng trắng được chuẩn hoá, trùng gộp', () async {
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([
        groundedReply(priceText(), [
          ('javascript:alert(document.cookie)', 'js'),
          ('JAVASCRIPT:alert(1)', 'js hoa'),
          ('file:///sdcard/secret.jpg', 'file'),
          ('data:text/html;base64,PHNjcmlwdD4=', 'data'),
          ('intent://scan/#Intent;scheme=zxing;end', 'intent'),
          ('content://media/external/images', 'content'),
          ('//cdn.shop.vn/x', 'không scheme'),
          ('https://', 'không host'),
          ('  https://pad.vn/x  ', 'có đệm'),
          ('https://pad.vn/x', 'trùng sau trim'),
          ('HTTP://Shop.VN/a', 'scheme hoa'),
        ]),
      ]);
      final e = await buildPriceService(
        repo: repo,
        adapter: adapter,
      ).estimate(checkId);
      expect(e.sources.map((s) => s.uri), [
        'https://pad.vn/x',
        'HTTP://Shop.VN/a',
      ]);
      expect(e.grounded, isTrue);
    });

    test('toàn nguồn không hợp lệ → grounded=false, không nguồn (nhãn "không có nguồn")', () async {
      final checkId = await seedDoneClothing(repo);
      final adapter = FakeAdapter([
        groundedReply(priceText(), [
          ('javascript:void(0)', 'x'),
          ('file:///etc/hosts', 'y'),
        ]),
      ]);
      final e = await buildPriceService(
        repo: repo,
        adapter: adapter,
      ).estimate(checkId);
      expect(e.grounded, isFalse);
      expect(e.sources, isEmpty);
      final saved = PriceEstimate.fromJson(
        (await repo.getCheck(checkId))!.priceJson,
      );
      expect(saved.grounded, isFalse);
      expect(saved.sources, isEmpty);
    });

    test(
      'dự phòng (không tool) KHÔNG mang nguồn dù phản hồi có groundingMetadata',
      () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([
          FakeReply(429, '{}'),
          groundedReply(priceText(), [('https://shop.vn/a', 'Shop')]),
        ]);
        final e = await buildPriceService(
          repo: repo,
          adapter: adapter,
        ).estimate(checkId);
        expect(e.grounded, isFalse);
        expect(e.sources, isEmpty);
      },
    );
  });

  group('tiền tệ', () {
    test(
      'cài đặt USD: prompt yêu cầu USD, giá lưu theo mã AI trả, không quy đổi',
      () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([
          FakeReply.text('{"currency":"USD","low":20,"high":35,"basis":"x"}'),
        ]);
        final e = await buildPriceService(
          repo: repo,
          adapter: adapter,
          currency: 'USD',
        ).estimate(checkId);
        expect([e.currency, e.low, e.high], ['USD', 20, 35]);
      },
    );

    test('đổi cài đặt sang USD SAU khi đã có giá VND: giá cũ đọc lại vẫn VND, số không đổi', () async {
      final checkId = await seedDoneClothing(repo);
      await buildPriceService(
        repo: repo,
        adapter: FakeAdapter([FakeReply.text(priceText())]),
        currency: 'VND',
      ).estimate(checkId);
      // Đọc lại giá đã lưu không phụ thuộc cài đặt tiền tệ hiện tại.
      final saved = PriceEstimate.fromJson(
        (await repo.getCheck(checkId))!.priceJson,
      );
      expect([saved.currency, saved.low, saved.high], ['VND', 150000, 250000]);
    });

    test(
      'AI trả mã tiền tệ lạ: lưu nguyên mã, không giả làm VND/USD',
      () async {
        final checkId = await seedDoneClothing(repo);
        final adapter = FakeAdapter([
          FakeReply.text('{"currency":"jpy","low":3000,"high":5000}'),
        ]);
        final e = await buildPriceService(
          repo: repo,
          adapter: adapter,
        ).estimate(checkId);
        expect(e.currency, 'JPY');
      },
    );
  });

  group('bước giá trong luồng phân tích', () {
    late FakeAdapter adapter;

    AnalysisService build(List<FakeReply> replies) {
      adapter = FakeAdapter(replies);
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
        prices: buildPriceService(repo: repo, adapter: adapter),
      );
    }

    Map<String, Object?> clothingResult() => {
      'summary': 'Áo còn tốt',
      'confidence': 85,
      'missingInfo': <String>[],
      'recommendations': <String>[],
      'condition': {'grade': 'B', 'description': 'ok', 'defects': <Object?>[]},
      'authenticity': {
        'verdict': 'likely_authentic',
        'checkpoints': [
          {'name': 'Mác', 'observation': 'rõ', 'result': 'pass'},
        ],
        'redFlags': <String>[],
      },
      'care': {'tips': <String>[], 'warnings': <String>[]},
    };

    Future<String> clothingCheck() async {
      final draft = await repo.createDraft('clothing');
      await repo.updateContext(draft.check.id, {
        'want_price': true,
        'check_authenticity': true,
      });
      for (final s in ['front', 'brand_tag', 'care_label']) {
        await repo.addPhoto(
          checkId: draft.check.id,
          slotId: s,
          jpegBytes: ImageFixtures.jpg(
            ImageFixtures.checker(width: 800, height: 600),
          ),
          width: 800,
          height: 600,
          quality: ImageQuality.unknown,
        );
      }
      return draft.check.id;
    }

    test('grounding 429 + dự phòng 500: check vẫn done, price_json trống; thử lại sau thành công', () async {
      final id = await clothingCheck();
      final svc = build([
        ok(identifyJson(category: 'clothing')),
        ok(clothingResult()),
        FakeReply(429, '{}'),
        FakeReply(500, '{}'),
      ]);
      final out = await svc.analyze(id);

      expect(out.isRejected, isFalse);
      expect(toolFlags(adapter).sublist(2), [true, false]);
      var check = (await repo.getCheck(id))!;
      expect(check.state, CheckState.done);
      expect(check.priceJson, isNull);
      expect(check.resultJson, isNotNull);
      expect((await repo.getItem(check.itemId))!.latestCheckId, id);

      // "Thử lại" ở thẻ giá = gọi lại PriceService.estimate trên check đã xong.
      final retry = FakeAdapter([FakeReply.text(priceText())]);
      final e = await buildPriceService(
        repo: repo,
        adapter: retry,
      ).estimate(id);
      expect(e.low, 150000);
      check = (await repo.getCheck(id))!;
      expect(PriceEstimate.fromJson(check.priceJson).grounded, isFalse);
      expect(check.state, CheckState.done);
    });

    test('timeout ở bước giá không làm check chuyển sang failed', () async {
      final id = await clothingCheck();
      final svc = build([
        ok(identifyJson(category: 'clothing')),
        ok(clothingResult()),
        const FakeReply.network(),
      ]);
      await svc.analyze(id);
      expect((await repo.getCheck(id))!.state, CheckState.done);
      expect(adapter.requests, hasLength(3));
    });

    test(
      'huỷ ở bước giá: kết quả đã lưu được giữ, không có price_json',
      () async {
        final id = await clothingCheck();
        final svc = build([
          ok(identifyJson(category: 'clothing')),
          ok(clothingResult()),
          FakeReply.text(priceText()),
        ]);
        final token = CancelToken();
        await svc.analyze(
          id,
          cancelToken: token,
          onStep: (s) {
            if (s == AnalysisStep.pricing) token.cancel();
          },
        );
        final check = (await repo.getCheck(id))!;
        expect(check.state, CheckState.done);
        expect(check.resultJson, isNotNull);
        expect(check.priceJson, isNull);
      },
    );
  });
}
