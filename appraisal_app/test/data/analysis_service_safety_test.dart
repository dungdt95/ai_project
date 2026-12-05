import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/result_policy.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

const _key = 'KEY-SECRET';

Map<String, Object?> identifyJson({
  String category = 'plant',
  String name = 'Trầu bà lá xẻ',
  bool dangerous = false,
}) => {
  'isAnalyzable': true,
  'categoryId': category,
  'name': name,
  'scientificName': 'Monstera deliciosa',
  'identifyConfidence': 90,
  'possiblyDangerous': dangerous,
  'keyFeatures': <String>[],
  'suggestedModules': <String>[],
  'suggestedShots': <Object?>[],
};

Map<String, Object?> plantAnalysis({
  List<String> recommendations = const [],
  int confidence = 95,
}) => {
  'summary': 'Cây ổn',
  'confidence': confidence,
  'missingInfo': <String>[],
  'recommendations': recommendations,
  'health': {
    'status': 'healthy',
    'urgency': 'none',
    'issues': <Object?>[],
    'actions': <Object?>[],
  },
  'care': {'tips': <String>[], 'warnings': <String>[]},
};

Map<String, Object?> animalAnalysis() => {
  'summary': 'Mèo mệt',
  'confidence': 95,
  'missingInfo': <String>[],
  'recommendations': <String>[],
  'health': {
    'status': 'healthy',
    'urgency': 'none',
    'issues': <Object?>[],
    'actions': [
      {'text': 'Cho uống liều 5 mg/kg', 'priority': 'now'},
      {'text': 'Đưa đến thú y', 'priority': 'now'},
    ],
  },
  'care': {'tips': <String>[], 'warnings': <String>[]},
};

FakeReply ok(Map<String, Object?> json) => FakeReply.text(jsonEncode(json));

/// Adapter trả lời theo loại bước (nhận dạng / phân tích) thay vì theo thứ tự.
class StepAdapter implements HttpClientAdapter {
  StepAdapter({required this.identify, required this.analysis});

  FakeReply identify;
  FakeReply analysis;
  final List<RequestOptions> requests = [];
  final List<Object?> bodies = [];

  bool isIdentify(Object? body) {
    final schema =
        ((body! as Map)['generationConfig']! as Map)['responseSchema']! as Map;
    return (schema['properties']! as Map).containsKey('isAnalyzable');
  }

  int get identifyCalls => bodies.where(isIdentify).length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    bodies.add(options.data);
    await Future<void>.delayed(Duration.zero);
    final r = isIdentify(options.data) ? identify : analysis;
    return ResponseBody.fromString(
      r.body,
      r.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Repo cho phép chèn lỗi DB vào từng thao tác.
class FlakyRepo extends ItemRepository {
  FlakyRepo({required super.db, required super.photos});

  bool failSave = false;
  bool failSetFailed = false;
  bool failAll = false;

  @override
  Future<void> saveAnalysis({
    required String checkId,
    required Map<String, Object?> identifyJson,
    required Map<String, Object?> resultJson,
    required List<String> policyNotes,
    required String model,
    required String promptVersion,
    String? identifiedName,
    String? statusLabel,
    String searchTerms = '',
  }) {
    if (failSave) throw StateError('DB đầy: $_key');
    return super.saveAnalysis(
      checkId: checkId,
      identifyJson: identifyJson,
      resultJson: resultJson,
      policyNotes: policyNotes,
      model: model,
      promptVersion: promptVersion,
      identifiedName: identifiedName,
      statusLabel: statusLabel,
      searchTerms: searchTerms,
    );
  }

  @override
  Future<void> setCheckState(String checkId, CheckState state) {
    if (failAll || (failSetFailed && state == CheckState.failed)) {
      throw StateError('DB khoá');
    }
    return super.setCheckState(checkId, state);
  }
}

void main() {
  late Database db;
  late Directory support;
  late FlakyRepo repo;
  late PhotoStore store;
  late MemoryKeyStore keys;
  late String checkId;
  late String itemId;
  late StepAdapter adapter;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('analysis_safety_');
    store = PhotoStore(() async => support);
    repo = FlakyRepo(db: db, photos: store);
    keys = MemoryKeyStore(_key);
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Future<void> addPhoto(String slot) => repo.addPhoto(
    checkId: checkId,
    slotId: slot.isEmpty ? null : slot,
    jpegBytes: ImageFixtures.jpg(
      ImageFixtures.checker(width: 800, height: 600),
    ),
    width: 800,
    height: 600,
    quality: ImageQuality.unknown,
  );

  AnalysisService service() => AnalysisService(
    items: repo,
    photos: store,
    categories: CategoryRepository(
      () => File('assets/categories/categories.json').readAsString(),
    ),
    client: GeminiClient(
      GeminiClient.createDio()..httpClientAdapter = adapter,
      delay: (_) async {},
    ),
    keys: keys,
    onboarding: FakeOnboardingRepository(accepted: true),
    processor: const ImageProcessor(),
    settings: () => const AiSettings(model: 'gemini-test'),
  );

  Future<AnalysisService> setup({
    String category = 'plant',
    List<String> slots = const ['whole', 'leaf_top'],
    Map<String, Object?> answers = const {'location': 'Ban công'},
    FakeReply? identify,
    FakeReply? analysis,
  }) async {
    final draft = await repo.createDraft(category);
    checkId = draft.check.id;
    itemId = draft.item.id;
    await repo.updateContext(checkId, answers);
    for (final s in slots) {
      await addPhoto(s);
    }
    adapter = StepAdapter(
      identify: identify ?? ok(identifyJson(category: category)),
      analysis: analysis ?? ok(plantAnalysis()),
    );
    return service();
  }

  Future<String> rawCheckRows() async {
    final rows = await db.query('checks');
    final items = await db.query('items');
    return jsonEncode([rows, items]);
  }

  group('thiếu ô bắt buộc vẫn phân tích', () {
    test(
      'plant thiếu cả 2 ô bắt buộc: có kết quả, confidence <= 40, có note',
      () async {
        final svc = await setup(slots: ['stem', '']);
        final out = await svc.analyze(checkId);
        expect(out.isRejected, isFalse);
        final check = (await repo.getCheck(checkId))!;
        expect(check.state, CheckState.done);
        expect(check.resultJson!['confidence'], 40);
        expect(
          check.policyNotes!.any((n) => n.contains('Thiếu 2 ảnh')),
          isTrue,
        );
        expect(await repo.photosOfCheck(checkId), hasLength(2));
      },
    );

    test('thiếu 1 ô bắt buộc: confidence <= 60', () async {
      final svc = await setup(slots: ['whole']);
      await svc.analyze(checkId);
      final check = (await repo.getCheck(checkId))!;
      expect(check.resultJson!['confidence'], 60);
    });

    test(
      'clothing thiếu ô: authenticity bị ép inconclusive trong dữ liệu đã lưu',
      () async {
        final clothing = {
          'summary': 'Áo',
          'confidence': 90,
          'missingInfo': <String>[],
          'recommendations': <String>[],
          'condition': {
            'grade': 'A',
            'description': 'tốt',
            'defects': <Object?>[],
          },
          'authenticity': {
            'verdict': 'likely_authentic',
            'checkpoints': [
              {'name': 'mác', 'observation': '', 'result': 'pass'},
            ],
            'redFlags': <String>[],
          },
          'care': {'tips': <String>[], 'warnings': <String>[]},
        };
        final svc = await setup(
          category: 'clothing',
          slots: ['front'],
          answers: {'check_authenticity': true},
          analysis: ok(clothing),
        );
        final out = await svc.analyze(checkId);
        expect(out.isRejected, isFalse);
        final saved = (await repo.getCheck(checkId))!.resultJson!;
        expect((saved['authenticity']! as Map)['verdict'], 'inconclusive');
        expect(saved['confidence'], lessThanOrEqualTo(40));
      },
    );
  });

  group('ảnh bị xoá giữa chừng', () {
    test('xoá file giữa bước 1 và bước 2: lỗi tiếng Việt, failed, giữ nhận dạng + DB', () async {
      final svc = await setup(
        slots: ['whole', 'leaf_top', 'problem', 'stem', 'soil'],
      );
      final photos = await repo.photosOfCheck(checkId);
      // Ảnh thứ 5 không nằm trong 3 ảnh của bước 1 nên chưa được nén/cache.
      final victim = photos.last;
      await expectLater(
        svc.analyze(
          checkId,
          onStep: (s) async {
            if (s == AnalysisStep.analyzing) {
              final f = await store.fileFor(itemId, victim.fileName);
              if (f.existsSync()) f.deleteSync();
            }
          },
        ),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'm',
            contains('chụp lại'),
          ),
        ),
      );
      final check = (await repo.getCheck(checkId))!;
      expect(check.state, CheckState.failed);
      expect(check.identifyJson, isNotNull);
      expect(check.resultJson, isNull);
      expect(check.contextAnswers, {'location': 'Ban công'});
      expect(await repo.photosOfCheck(checkId), hasLength(5));
      expect(adapter.identifyCalls, 1);
    });

    test(
      'thư mục ảnh của hồ sơ bị xoá hẳn: lỗi tiếng Việt, không crash',
      () async {
        final svc = await setup();
        final dir = Directory('${support.path}${Platform.pathSeparator}');
        for (final e in support.listSync(recursive: true)) {
          if (e is File && e.path.endsWith('.jpg')) e.deleteSync();
        }
        expect(dir.existsSync(), isTrue);
        await expectLater(svc.analyze(checkId), throwsA(isA<AiException>()));
        expect((await repo.getCheck(checkId))!.state, CheckState.failed);
      },
    );
  });

  group('lỗi DB khi lưu', () {
    test('saveAnalysis ném lỗi: check về failed (không kẹt analyzing), lỗi tiếng Việt, không lộ key', () async {
      final svc = await setup();
      repo.failSave = true;
      final e = await svc
          .analyze(checkId)
          .then<Object>((_) => 'no error', onError: (Object e) => e);
      expect(e, isA<AiException>());
      final msg = (e as AiException).message;
      expect(msg, isNot(contains(_key)));
      expect(msg, contains('lỗi'));
      final check = (await repo.getCheck(checkId))!;
      expect(check.state, CheckState.failed);
      expect(check.resultJson, isNull);
      expect(check.identifyJson, isNotNull);
      expect(await repo.photosOfCheck(checkId), hasLength(2));
      expect(await rawCheckRows(), isNot(contains(_key)));
    });

    test(
      'sau khi DB hết lỗi, Thử lại thành công và không nhận dạng lại',
      () async {
        final svc = await setup();
        repo.failSave = true;
        await expectLater(svc.analyze(checkId), throwsA(isA<AiException>()));
        repo.failSave = false;
        await svc.analyze(checkId);
        expect((await repo.getCheck(checkId))!.state, CheckState.done);
        expect(adapter.identifyCalls, 1);
      },
    );

    test(
      'đặt trạng thái failed cũng lỗi: vẫn ném AiException (không crash lạ)',
      () async {
        final svc = await setup();
        repo.failSave = true;
        repo.failSetFailed = true;
        await expectLater(svc.analyze(checkId), throwsA(isA<AiException>()));
      },
    );

    test('lỗi DB ngay khi đặt analyzing: ném lỗi và ảnh còn nguyên', () async {
      final svc = await setup();
      repo.failAll = true;
      await expectLater(svc.analyze(checkId), throwsA(anything));
      repo.failAll = false;
      expect(await repo.photosOfCheck(checkId), hasLength(2));
      expect((await repo.getCheck(checkId))!.state, isNot(CheckState.done));
    });
  });

  group('gọi analyze đồng thời', () {
    test('hai lần cùng lúc: cả hai kết thúc, trạng thái cuối done, chỉ một kết quả hợp lệ', () async {
      final svc = await setup();
      final results = await Future.wait([
        svc.analyze(checkId).then<Object>((o) => o, onError: (Object e) => e),
        svc.analyze(checkId).then<Object>((o) => o, onError: (Object e) => e),
      ]);
      for (final r in results) {
        expect(r, isA<AnalysisOutcome>());
      }
      final check = (await repo.getCheck(checkId))!;
      expect(check.state, CheckState.done);
      expect(check.resultJson, isNotNull);
      final rows = await db.query(
        'checks',
        where: 'item_id = ?',
        whereArgs: [itemId],
      );
      expect(rows, hasLength(1));
    });
  });

  group('đổi danh mục rồi phân tích', () {
    test(
      'plant -> animal với nhận dạng cũ: module và ô theo danh mục mới',
      () async {
        final svc = await setup(
          slots: ['whole', 'leaf_top'],
          analysis: ok(animalAnalysis()),
        );
        await svc.identify(checkId); // lưu identify_json (plant)
        await repo.changeCategory(itemId, 'animal');
        await svc.analyze(checkId);

        expect(adapter.identifyCalls, 1, reason: 'dùng lại nhận dạng');
        final schema =
            ((adapter.bodies.last! as Map)['generationConfig']!
                    as Map)['responseSchema']!
                as Map;
        final props = (schema['properties']! as Map).keys;
        expect(props, containsAll(['health', 'care']));
        expect(props, isNot(contains('condition')));
        final check = (await repo.getCheck(checkId))!;
        expect(check.state, CheckState.done);
        // Animal: ô bắt buộc whole + face; chỉ có whole -> thiếu 1 -> confidence <= 60.
        expect(check.resultJson!['confidence'], lessThanOrEqualTo(60));
      },
    );

    test('danh mục không còn tồn tại trong catalog: lỗi tiếng Việt, check không kẹt', () async {
      final svc = await setup();
      await repo.changeCategory(itemId, 'khong_co');
      await expectLater(
        svc.analyze(checkId),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'm',
            contains('không còn'),
          ),
        ),
      );
      expect(
        (await repo.getCheck(checkId))!.state,
        isNot(CheckState.analyzing),
      );
      expect(adapter.requests, isEmpty);
    });
  });

  group('nhận dạng đã lưu', () {
    test('identify_json trong DB hỏng/sai hình dạng: không lộ DataFormatException, không kẹt', () async {
      for (final bad in ['{"name": 5', '[1,2,3]']) {
        final svc = await setup();
        await db.update(
          'checks',
          {'identify_json': bad},
          where: 'id = ?',
          whereArgs: [checkId],
        );
        Object? error;
        try {
          await svc.analyze(checkId);
        } on Object catch (e) {
          error = e;
        }
        expect(
          error == null || error is AiException,
          isTrue,
          reason: '$bad -> $error',
        );
        final rows = await db.query(
          'checks',
          where: 'id = ?',
          whereArgs: [checkId],
        );
        expect(rows.single['state'], isNot('analyzing'));
      }
    });

    test('reidentify: true bỏ qua nhận dạng đã lưu', () async {
      final svc = await setup();
      await svc.identify(checkId);
      await svc.analyze(checkId, reidentify: true);
      expect(adapter.identifyCalls, 2);
    });

    test(
      'bước 2 lỗi 500 rồi Thử lại: không nhận dạng lại, lần 2 thành công',
      () async {
        final svc = await setup(analysis: const FakeReply(500, '{}'));
        await expectLater(svc.analyze(checkId), throwsA(isA<AiException>()));
        adapter.analysis = ok(plantAnalysis());
        await svc.analyze(checkId);
        expect(adapter.identifyCalls, 1);
        expect((await repo.getCheck(checkId))!.state, CheckState.done);
      },
    );
  });

  group('search_text từ tên nhận dạng', () {
    test('tên hoa, có Đ, bỏ dấu đầy đủ', () async {
      final svc = await setup(
        identify: ok(identifyJson(name: 'Cây Đa Búp ĐỎ')),
      );
      await svc.analyze(checkId);
      final item = (await repo.getItem(itemId))!;
      expect(item.searchText, contains('cay da bup do'));
      expect(item.searchText, isNot(contains('đ')));
    });

    test('tên AI trả dạng NFD vẫn tìm được bằng chữ không dấu', () async {
      final svc = await setup(identify: ok(identifyJson(name: 'Trầu bà')));
      await svc.analyze(checkId);
      final item = (await repo.getItem(itemId))!;
      expect(item.searchText, contains('trau ba'));
      final found = await repo.listItems(const ItemFilter(query: 'trau ba'));
      expect(found.map((s) => s.item.id), contains(itemId));
    });

    test('tên có ký tự LIKE (%, _) không làm hỏng lưu', () async {
      final svc = await setup(
        identify: ok(identifyJson(name: '100% cotton_áo')),
      );
      await svc.analyze(checkId);
      expect((await repo.getCheck(checkId))!.state, CheckState.done);
    });
  });

  group('chốt chặn trên dữ liệu đã lưu', () {
    test(
      'động vật + "Khó thở": urgency urgent, nhãn Khẩn cấp, dòng liều bị ẩn',
      () async {
        final svc = await setup(
          category: 'animal',
          slots: ['whole', 'face'],
          answers: {
            'symptoms': ['Ho', 'Khó thở'],
          },
          analysis: ok(animalAnalysis()),
        );
        await svc.analyze(checkId);
        final check = (await repo.getCheck(checkId))!;
        final health = check.resultJson!['health'] as Map;
        expect(health['urgency'], 'urgent');
        final actions = [
          for (final a in health['actions'] as List) (a as Map)['text'],
        ];
        expect(actions, ['Đưa đến thú y']);
        expect((await repo.getItem(itemId))!.statusLabel, 'Khẩn cấp');
        expect(check.policyNotes!.any((n) => n.contains('Đã ẩn')), isTrue);
      },
    );

    test(
      'possiblyDangerous: cảnh báo nguy hiểm được lưu trong care.warnings',
      () async {
        final svc = await setup(identify: ok(identifyJson(dangerous: true)));
        await svc.analyze(checkId);
        final care = (await repo.getCheck(checkId))!.resultJson!['care'] as Map;
        expect(care['warnings'], contains(dangerWarning));
      },
    );

    test(
      'cây: dòng "ăn được" trong khuyến nghị không bao giờ được lưu',
      () async {
        final svc = await setup(
          analysis: ok(
            plantAnalysis(recommendations: ['Lá ăn được.', 'Tưới đều']),
          ),
        );
        await svc.analyze(checkId);
        final recs = (await repo.getCheck(checkId))!
            .resultJson!['recommendations'];
        expect(recs, ['Tưới đều']);
      },
    );
  });

  group('huỷ và lỗi ở bước 1', () {
    test(
      'huỷ khi vừa vào bước nhận dạng: AiCancelledException, về draft, ảnh giữ',
      () async {
        final svc = await setup();
        final token = CancelToken();
        await expectLater(
          svc.analyze(
            checkId,
            cancelToken: token,
            onStep: (s) {
              if (s == AnalysisStep.identifying) token.cancel();
            },
          ),
          throwsA(isA<AiCancelledException>()),
        );
        final check = (await repo.getCheck(checkId))!;
        expect(check.state, CheckState.draft);
        expect(check.identifyJson, isNull);
        expect(await repo.photosOfCheck(checkId), hasLength(2));
      },
    );

    test(
      'bước 1 trả JSON sai danh mục / thiếu name: failed, ảnh + ngữ cảnh giữ',
      () async {
        final svc = await setup(
          identify: ok({'isAnalyzable': true, 'categoryId': 'plant'}),
        );
        await expectLater(svc.analyze(checkId), throwsA(isA<AiException>()));
        final check = (await repo.getCheck(checkId))!;
        expect(check.state, CheckState.failed);
        expect(check.contextAnswers, {'location': 'Ban công'});
        expect(adapter.identifyCalls, 2, reason: 'retry JSON đúng 1 lần');
      },
    );

    test('identify() trả danh mục lạ -> dùng danh mục hiện tại', () async {
      final svc = await setup(identify: ok(identifyJson(category: 'xe_hoi')));
      final out = await svc.identify(checkId);
      expect(out.result!.categoryId, 'plant');
    });
  });

  test('key không bị ghi vào DB trong luồng thành công', () async {
    final svc = await setup();
    await svc.analyze(checkId);
    expect(await rawCheckRows(), isNot(contains(_key)));
    for (final r in adapter.requests) {
      expect(r.uri.toString(), isNot(contains(_key)));
    }
  });
}
