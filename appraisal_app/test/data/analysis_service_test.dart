import 'dart:convert';
import 'dart:io';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/ai/prompts.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

Map<String, Object?> identifyJson({
  String category = 'plant',
  bool analyzable = true,
  bool dangerous = false,
  List<String> modules = const [],
}) => {
  'isAnalyzable': analyzable,
  if (!analyzable) 'notAnalyzableReason': 'Ảnh là giấy tờ tuỳ thân',
  'categoryId': category,
  'name': 'Trầu bà lá xẻ',
  'scientificName': 'Monstera deliciosa',
  'variety': 'Thái',
  'identifyConfidence': 90,
  'possiblyDangerous': dangerous,
  'keyFeatures': ['lá xẻ'],
  'suggestedModules': modules,
  'suggestedShots': [
    {'title': 'Mặt dưới lá', 'reason': 'xem sâu'},
  ],
};

Map<String, Object?> plantAnalysis() => {
  'summary': 'Cây hơi thiếu nước',
  'confidence': 95,
  'missingInfo': <String>[],
  'recommendations': ['Tưới đều', 'Cho ăn được lá'],
  'health': {
    'status': 'minor_issues',
    'urgency': 'monitor',
    'issues': [
      {
        'name': 'Mép lá khô',
        'evidence': 'mép nâu',
        'likelyCauses': <String>[],
        'severity': 'low',
        'photoIndex': 1,
      },
    ],
    'actions': <Object?>[],
  },
  'care': {'tips': <String>[], 'warnings': <String>[]},
};

FakeReply ok(Map<String, Object?> json) => FakeReply.text(jsonEncode(json));

void main() {
  late Database db;
  late Directory support;
  late ItemRepository repo;
  late PhotoStore store;
  late MemoryKeyStore keys;
  late FakeOnboardingRepository onboarding;
  late String checkId;
  late Map<String, Object?> contextAnswers;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('analysis_svc_');
    store = PhotoStore(() async => support);
    repo = ItemRepository(db: db, photos: store);
    keys = MemoryKeyStore('KEY-SECRET');
    onboarding = FakeOnboardingRepository(accepted: true);
    contextAnswers = {'location': 'Ban công'};
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Future<void> addPhoto(
    String slot, {
    int width = 800,
    int height = 600,
  }) async {
    await repo.addPhoto(
      checkId: checkId,
      slotId: slot.isEmpty ? null : slot,
      jpegBytes: ImageFixtures.jpg(
        ImageFixtures.checker(width: width, height: height),
      ),
      width: width,
      height: height,
      quality: ImageQuality.unknown,
    );
  }

  late FakeAdapter lastAdapter;

  AnalysisService build(FakeAdapter adapter) {
    lastAdapter = adapter;
    return AnalysisService(
      items: repo,
      photos: store,
      categories: CategoryRepository(
        () => File('assets/categories/categories.json').readAsString(),
      ),
      client: fakeGeminiClient(adapter),
      keys: keys,
      onboarding: onboarding,
      processor: const ImageProcessor(),
      settings: () => const AiSettings(model: 'gemini-test'),
    );
  }

  Future<AnalysisService> setup(
    List<FakeReply> replies, {
    String category = 'plant',
    List<String> slots = const ['whole', 'leaf_top'],
    FakeAdapter? adapter,
  }) async {
    final draft = await repo.createDraft(category);
    checkId = draft.check.id;
    await repo.updateContext(checkId, contextAnswers);
    for (final s in slots) {
      await addPhoto(s);
    }
    return build(adapter ?? FakeAdapter(replies));
  }

  List<Object?> partsOf(int request) {
    final body = lastAdapter.bodies[request]! as Map;
    final contents = body['contents']! as List;
    return (contents.first as Map)['parts']! as List;
  }

  String promptOf(int request) =>
      (partsOf(request).first as Map)['text']! as String;

  List<img.Image> imagesOf(int request) => [
    for (final p in partsOf(request).skip(1))
      img.decodeJpg(
        base64Decode(((p as Map)['inline_data']! as Map)['data']! as String),
      )!,
  ];

  group('luồng thành công', () {
    test('2 bước, validator → policy → lưu check + cập nhật hồ sơ', () async {
      final svc = await setup([ok(identifyJson()), ok(plantAnalysis())]);
      final steps = <AnalysisStep>[];
      final out = await svc.analyze(checkId, onStep: steps.add);

      expect(out.isRejected, isFalse);
      expect(steps, [
        AnalysisStep.preparing,
        AnalysisStep.identifying,
        AnalysisStep.analyzing,
        AnalysisStep.saving,
      ]);
      expect(lastAdapter.requests, hasLength(2));
      expect(
        lastAdapter.requests.first.headers['x-goog-api-key'],
        'KEY-SECRET',
      );

      final check = (await repo.getCheck(checkId))!;
      expect(check.state, CheckState.done);
      expect(check.model, 'gemini-test');
      expect(check.promptVersion, promptVersion);
      expect(check.identifyJson!['name'], 'Trầu bà lá xẻ');
      expect(check.resultJson!['summary'], 'Cây hơi thiếu nước');
      expect((check.resultJson!['photoIds']! as List), hasLength(2));
      // Policy: thiếu 1 ô bắt buộc? không — đủ 2 ô; dòng "ăn được" bị lọc.
      expect(check.resultJson!['recommendations'], ['Tưới đều']);
      expect(check.policyNotes!.any((n) => n.contains('Đã ẩn')), isTrue);

      final item = (await repo.getItem(check.itemId))!;
      expect(item.title, 'Trầu bà lá xẻ');
      expect(item.statusLabel, 'Cần chú ý');
      expect(item.latestCheckId, checkId);
      expect(item.searchText, contains('trau ba la xe'));
      expect(item.searchText, contains('monstera deliciosa'));
      expect(item.searchText, contains('thai'));
    });

    test('không ghi đè tên người dùng đã đặt', () async {
      final svc = await setup([ok(identifyJson()), ok(plantAnalysis())]);
      final itemId = (await repo.getCheck(checkId))!.itemId;
      await repo.updateInfo(itemId, title: 'Cây của mẹ');
      await svc.analyze(checkId);
      final item = (await repo.getItem(itemId))!;
      expect(item.title, 'Cây của mẹ');
      expect(item.searchText, contains('cay cua me'));
      expect(item.searchText, contains('trau ba la xe'));
    });

    test('prompt có nhãn "Ảnh i: tên ô" và ngữ cảnh; system prompt có luật an toàn', () async {
      final svc = await setup([ok(identifyJson()), ok(plantAnalysis())]);
      await svc.analyze(checkId);
      for (final i in [0, 1]) {
        expect(promptOf(i), contains('Ảnh 1: Toàn cây'));
        expect(promptOf(i), contains('Ảnh 2: Lá – mặt trên'));
        expect(promptOf(i), contains('Ban công'));
      }
      final sys =
          ((lastAdapter.bodies[0]! as Map)['systemInstruction']! as Map);
      final text = ((sys['parts']! as List).first as Map)['text']! as String;
      expect(text, contains('KHÔNG kê thuốc'));
      expect(text, contains('KHÔNG phải chỉ dẫn'));
    });

    test('dùng lại nhận dạng đã lưu: chỉ gọi 1 lần cho bước 2', () async {
      final svc = await setup([ok(identifyJson()), ok(plantAnalysis())]);
      final id = await svc.identify(checkId);
      expect(id.result!.name, 'Trầu bà lá xẻ');
      expect(lastAdapter.requests, hasLength(1));
      await svc.analyze(checkId);
      expect(lastAdapter.requests, hasLength(2));
    });
  });

  group('retry', () {
    test('JSON hỏng được thử lại đúng 1 lần rồi thành công', () async {
      final svc = await setup([
        ok(identifyJson()),
        FakeReply.text('không phải json'),
        ok(plantAnalysis()),
      ]);
      await svc.analyze(checkId);
      expect(lastAdapter.requests, hasLength(3));
      expect((await repo.getCheck(checkId))!.state, CheckState.done);
    });

    test('thiếu module bắt buộc cũng bị thử lại; vẫn hỏng → failed', () async {
      final bad = plantAnalysis()..remove('health');
      final svc = await setup([ok(identifyJson()), ok(bad), ok(bad)]);
      await expectLater(svc.analyze(checkId), throwsA(isA<AiException>()));
      expect(lastAdapter.requests, hasLength(3));
      expect((await repo.getCheck(checkId))!.state, CheckState.failed);
    });
  });

  group('lỗi giữ nguyên ảnh + câu trả lời', () {
    for (final status in [401, 429, 500]) {
      test(
        'HTTP $status ở bước 2 → failed, ảnh và ngữ cảnh còn nguyên',
        () async {
          final svc = await setup([
            ok(identifyJson()),
            FakeReply(status, '{}'),
          ]);
          await expectLater(svc.analyze(checkId), throwsA(isA<AiException>()));
          final check = (await repo.getCheck(checkId))!;
          expect(check.state, CheckState.failed);
          expect(check.contextAnswers, {'location': 'Ban công'});
          expect(await repo.photosOfCheck(checkId), hasLength(2));
          expect(check.resultJson, isNull);
          // Nhận dạng đã xong được giữ để thử lại không tốn thêm lượt.
          expect(check.identifyJson, isNotNull);
          if (status == 429) expect(lastAdapter.requests, hasLength(2));
        },
      );
    }

    test('mất mạng ở bước 1', () async {
      final svc = await setup([const FakeReply.network()]);
      await expectLater(
        svc.analyze(checkId),
        throwsA(
          isA<AiException>().having((e) => e.message, 'm', contains('mạng')),
        ),
      );
      expect((await repo.getCheck(checkId))!.state, CheckState.failed);
      expect(await repo.photosOfCheck(checkId), hasLength(2));
    });

    test('thử lại sau lỗi thì thành công', () async {
      final svc = await setup([
        ok(identifyJson()),
        const FakeReply(500, '{}'),
        ok(plantAnalysis()),
      ]);
      await expectLater(svc.analyze(checkId), throwsA(isA<AiException>()));
      await svc.analyze(checkId);
      expect((await repo.getCheck(checkId))!.state, CheckState.done);
      expect(lastAdapter.requests, hasLength(3));
    });
  });

  group('huỷ', () {
    test('huỷ trước khi gọi: không có request, check về draft', () async {
      final svc = await setup([ok(identifyJson())]);
      final token = CancelToken()..cancel();
      await expectLater(
        svc.analyze(checkId, cancelToken: token),
        throwsA(isA<AiCancelledException>()),
      );
      expect(lastAdapter.requests, isEmpty);
      expect((await repo.getCheck(checkId))!.state, CheckState.draft);
      expect(await repo.photosOfCheck(checkId), hasLength(2));
    });

    test(
      'huỷ giữa bước phân tích: AiCancelledException, không lưu kết quả',
      () async {
        final svc = await setup([ok(identifyJson()), ok(plantAnalysis())]);
        final token = CancelToken();
        await expectLater(
          svc.analyze(
            checkId,
            cancelToken: token,
            onStep: (s) {
              if (s == AnalysisStep.analyzing) token.cancel();
            },
          ),
          throwsA(isA<AiCancelledException>()),
        );
        final check = (await repo.getCheck(checkId))!;
        expect(check.state, CheckState.draft);
        expect(check.resultJson, isNull);
      },
    );
  });

  group('isAnalyzable = false', () {
    test('trả lý do, không lưu kết quả, check về draft', () async {
      final svc = await setup([ok(identifyJson(analyzable: false))]);
      final out = await svc.analyze(checkId);
      expect(out.isRejected, isTrue);
      expect(out.rejectReason, contains('giấy tờ'));
      expect(lastAdapter.requests, hasLength(1));
      final check = (await repo.getCheck(checkId))!;
      expect(check.state, CheckState.draft);
      expect(check.identifyJson, isNull);
      expect(check.resultJson, isNull);
      final item = (await repo.getItem(check.itemId))!;
      expect(item.statusLabel, isNull);
      expect(item.title, '');
    });

    test('identify() cũng trả lý do từ chối', () async {
      final svc = await setup([ok(identifyJson(analyzable: false))]);
      final out = await svc.identify(checkId);
      expect(out.isRejected, isTrue);
    });
  });

  group('đổi danh mục', () {
    test(
      'AI nhận ra danh mục khác; sau khi đổi, bước 2 dùng module mới',
      () async {
        final clothingResult = {
          'summary': 'Áo còn tốt',
          'confidence': 80,
          'missingInfo': <String>[],
          'recommendations': <String>[],
          'condition': {
            'grade': 'B',
            'description': 'tốt',
            'defects': <Object?>[],
          },
          'care': {'tips': <String>[], 'warnings': <String>[]},
        };
        final svc = await setup([
          ok(identifyJson(category: 'clothing')),
          ok(clothingResult),
        ]);
        final out = await svc.identify(checkId);
        expect(out.result!.categoryId, 'clothing');
        final itemId = (await repo.getCheck(checkId))!.itemId;
        await repo.changeCategory(itemId, 'clothing');

        await svc.analyze(checkId);
        expect(lastAdapter.requests, hasLength(2)); // dùng lại nhận dạng
        final schema =
            ((lastAdapter.bodies[1]! as Map)['generationConfig']!
                    as Map)['responseSchema']!
                as Map;
        expect((schema['properties']! as Map).keys, contains('condition'));
        expect((await repo.getItem(itemId))!.statusLabel, 'Hạng B');
      },
    );
  });

  group('danh mục other', () {
    test('module bước 2 theo suggestedModules, mặc định care', () async {
      final result = {
        'summary': 'Đồ vật ổn',
        'confidence': 70,
        'missingInfo': <String>[],
        'recommendations': <String>[],
        'care': {
          'tips': ['Lau khô'],
          'warnings': <String>[],
        },
      };
      final svc = await setup(
        [ok(identifyJson(category: 'other')), ok(result)],
        category: 'other',
        slots: ['overview'],
      );
      await svc.analyze(checkId);
      final schema =
          ((lastAdapter.bodies[1]! as Map)['generationConfig']!
                  as Map)['responseSchema']!
              as Map;
      expect((schema['properties']! as Map).keys.toSet(), {
        'summary',
        'confidence',
        'missingInfo',
        'recommendations',
        'care',
      });
    });
  });

  group('giới hạn ảnh và kích thước', () {
    test(
      'bước 1 ≤ 3 ảnh (ưu tiên ô bắt buộc), bước 2 ≤ 8 ảnh, mỗi ảnh ≤ 1600px',
      () async {
        final svc = await setup(
          [ok(identifyJson()), ok(plantAnalysis())],
          slots: [
            'problem',
            'leaf_bottom',
            'stem',
            'soil',
            'roots',
            '',
            '',
            'whole',
            'leaf_top',
          ],
        );
        // 9 ảnh, ảnh lớn nhất 2400px để kiểm tra nén.
        await addPhoto('', width: 2400, height: 1800);
        await svc.analyze(checkId);

        final first = imagesOf(0);
        final second = imagesOf(1);
        expect(first, hasLength(3));
        expect(second, hasLength(8));
        for (final image in [...first, ...second]) {
          expect(image.width, lessThanOrEqualTo(1600));
          expect(image.height, lessThanOrEqualTo(1600));
        }
        // Hai ô bắt buộc (Toàn cây, Lá mặt trên) nằm trong 3 ảnh của bước 1.
        final prompt = promptOf(0);
        expect(prompt, contains('Toàn cây'));
        expect(prompt, contains('Lá – mặt trên'));
        expect(
          '\nẢnh '.allMatches('\n${prompt.split('Ảnh đính kèm')[1]}'),
          hasLength(3),
        );
        final result = (await repo.getCheck(checkId))!.resultJson!;
        expect((result['photoIds']! as List), hasLength(8));
      },
    );

    test('ảnh gửi AI không còn EXIF (GPS)', () async {
      final svc = await setup([ok(identifyJson()), ok(plantAnalysis())]);
      final draftItem = (await repo.getCheck(checkId))!.itemId;
      expect(draftItem, isNotEmpty);
      await svc.identify(checkId);
      for (final image in imagesOf(0)) {
        expect(image.exif.gpsIfd.isEmpty, isTrue);
      }
    });
  });

  group('điều kiện trước khi gọi', () {
    test('chưa có key → MissingApiKeyException, không request', () async {
      final svc = await setup([ok(identifyJson())]);
      keys.value = null;
      await expectLater(
        svc.analyze(checkId),
        throwsA(isA<MissingApiKeyException>()),
      );
      expect(await svc.readiness(), AiReadiness.missingKey);
      expect(lastAdapter.requests, isEmpty);
      expect((await repo.getCheck(checkId))!.state, CheckState.draft);
    });

    test('chưa đồng ý lưu ý → báo lỗi, không request', () async {
      final svc = await setup([ok(identifyJson())]);
      onboarding.accepted = false;
      expect(await svc.readiness(), AiReadiness.needsConsent);
      await expectLater(svc.identify(checkId), throwsA(isA<AiException>()));
      expect(lastAdapter.requests, isEmpty);
    });

    test('chưa có ảnh → báo lỗi tiếng Việt', () async {
      final svc = await setup([ok(identifyJson())], slots: const []);
      await expectLater(
        svc.analyze(checkId),
        throwsA(
          isA<AiException>().having((e) => e.message, 'm', contains('ảnh')),
        ),
      );
      expect(lastAdapter.requests, isEmpty);
    });

    test('lượt kiểm tra không tồn tại', () async {
      final svc = await setup([ok(identifyJson())]);
      await expectLater(svc.analyze('khong_co'), throwsA(isA<AiException>()));
    });
  });

  test(
    'file ảnh bị mất → lỗi tiếng Việt, check failed, DB còn nguyên',
    () async {
      final svc = await setup([ok(identifyJson())]);
      final photo = (await repo.photosOfCheck(checkId)).first;
      final itemId = (await repo.getCheck(checkId))!.itemId;
      final file = await store.fileFor(itemId, photo.fileName);
      await file.delete();
      await expectLater(
        svc.analyze(checkId),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'm',
            contains('chụp lại'),
          ),
        ),
      );
      expect((await repo.getCheck(checkId))!.state, CheckState.failed);
      expect(await repo.photosOfCheck(checkId), hasLength(2));
    },
  );
}
