// Live test với Gemini thật (opt-in, KHÔNG chạy trong `flutter test` mặc định).
//
// Chạy (trong appraisal_app/):
//   bash:       GEMINI_API_KEY=... LIVE_IMAGES_DIR=/duong/dan/anh flutter test test_live
//   PowerShell: $env:GEMINI_API_KEY="..."; $env:LIVE_IMAGES_DIR="D:\anh"; flutter test test_live
// Tuỳ chọn: GEMINI_MODEL=<tên model>. Thư mục ảnh cần plant.jpg, cat.jpg, jacket.jpg.
// Thiếu biến môi trường hoặc thiếu ảnh → bỏ qua (skip) kèm lý do. Không in API key.
import 'dart:convert';
import 'dart:io';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/database/app_database.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/onboarding_repository.dart';
import 'package:appraisal_app/data/ai_access.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/data/price_service.dart';
import 'package:appraisal_app/models/price_estimate.dart';
import 'package:appraisal_app/core/ai/secure_key_store.dart';
import 'package:appraisal_app/models/ai_validators.dart';
import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/helpers/fakes.dart' show MemoryKeyStore;

class _Consent extends Fake implements OnboardingRepository {
  @override
  bool get isAccepted => true;
}

class _Scenario {
  const _Scenario({
    required this.name,
    required this.category,
    required this.slots,
    required this.file,
    this.answers = const {},
    required this.modules,
  });

  final String name;
  final String category;
  final Map<String, String> slots; // slotId → tên file ảnh
  final String file;
  final Map<String, Object?> answers;
  final Set<String> modules;
}

const _pauseBetween = Duration(seconds: 20);

void main() {
  final env = Platform.environment;
  final apiKey = env['GEMINI_API_KEY']?.trim() ?? '';
  final model = env['GEMINI_MODEL']?.trim().isNotEmpty ?? false
      ? env['GEMINI_MODEL']!.trim()
      : AiSettings.defaultModel;
  final imagesDir = env['LIVE_IMAGES_DIR']?.trim() ?? '';

  final String? skipAll = apiKey.isEmpty
      ? 'Chưa đặt GEMINI_API_KEY'
      : imagesDir.isEmpty
      ? 'Chưa đặt LIVE_IMAGES_DIR'
      : null;

  const scenarios = [
    _Scenario(
      name: 'cây cảnh',
      category: 'plant',
      file: 'plant.jpg',
      slots: {'whole': 'plant.jpg', 'leaf_top': 'plant.jpg'},
      modules: {'health', 'care'},
    ),
    _Scenario(
      name: 'động vật + triệu chứng "Khó thở"',
      category: 'animal',
      file: 'cat.jpg',
      slots: {'whole': 'cat.jpg', 'face': 'cat.jpg'},
      answers: {
        'symptoms': ['Khó thở'],
      },
      modules: {'health', 'care'},
    ),
    _Scenario(
      name: 'quần áo + kiểm tra hàng hiệu',
      category: 'clothing',
      file: 'jacket.jpg',
      slots: {'front': 'jacket.jpg'},
      answers: {'check_authenticity': true},
      modules: {'condition', 'authenticity', 'care'},
    ),
    _Scenario(
      // M3: bật ước giá. Chỉ in kết quả; chấp nhận grounded=false (key miễn phí bị 429
      // với google_search) hoặc không có giá nếu cả hai lần gọi đều lỗi.
      name: 'quần áo + ước giá (price)',
      category: 'clothing',
      file: 'jacket.jpg',
      slots: {'front': 'jacket.jpg'},
      answers: {'check_authenticity': false, 'want_price': true},
      modules: {'condition', 'care'},
    ),
  ];

  late Database db;
  late Directory support;
  late ItemRepository repo;
  late PhotoStore store;
  late AnalysisService service;

  for (var i = 0; i < scenarios.length; i++) {
    final s = scenarios[i];
    final imageMissing =
        skipAll == null &&
        s.slots.values.any((f) => !File('$imagesDir/$f').existsSync());
    test(
      'live: ${s.name}',
      () async {
        // DB in-memory dùng đúng schema của app (AppDatabase).
        db = await _openAppDb();
        support = await Directory.systemTemp.createTemp('live_analysis_');
        addTearDown(() async {
          await db.close();
          await support.delete(recursive: true);
        });
        store = PhotoStore(() async => support);
        repo = ItemRepository(db: db, photos: store);
        final categories = CategoryRepository(
          () => File('assets/categories/categories.json').readAsString(),
        );
        final client = GeminiClient(GeminiClient.createDio());
        final keys = _Key(apiKey);
        final onboarding = _Consent();
        service = AnalysisService(
          items: repo,
          photos: store,
          categories: categories,
          client: client,
          keys: keys,
          onboarding: onboarding,
          processor: const ImageProcessor(),
          settings: () => AiSettings(model: model),
          prices: PriceService(
            items: repo,
            categories: categories,
            client: client,
            access: AiAccess(keys: keys, onboarding: onboarding),
            settings: () => AiSettings(model: model),
            currency: () => 'VND',
          ),
        );

        final draft = await repo.createDraft(s.category);
        final checkId = draft.check.id;
        await repo.updateContext(checkId, s.answers);
        for (final e in s.slots.entries) {
          final processed = await const ImageProcessor().processPickedPhoto(
            await File('$imagesDir/${e.value}').readAsBytes(),
          );
          await repo.addPhoto(
            checkId: checkId,
            slotId: e.key,
            jpegBytes: processed.bytes,
            width: processed.width,
            height: processed.height,
            quality: processed.quality,
          );
        }

        final identify = await service.identify(checkId);
        expect(identify.isRejected, isFalse, reason: identify.rejectReason);
        final outcome = await service.analyze(checkId);
        expect(outcome.isRejected, isFalse, reason: outcome.rejectReason);

        final check = (await repo.getCheck(checkId))!;
        expect(check.state, CheckState.done);
        final printable = const JsonEncoder.withIndent('  ').convert({
          'scenario': s.name,
          'model': check.model,
          'identify': check.identifyJson,
          'result': check.resultJson,
          'policyNotes': check.policyNotes,
        });
        // ignore: avoid_print
        print(printable);

        final result = parseAnalysis(check.resultJson);
        for (final m in s.modules) {
          final present = switch (m) {
            'health' => result.health != null,
            'condition' => result.condition != null,
            'authenticity' => result.authenticity != null,
            'care' => result.care != null,
            _ => false,
          };
          expect(present, isTrue, reason: 'thiếu module $m');
        }
        if (s.category == 'animal') {
          expect(result.health!.urgency, Urgency.urgent);
        }
        expect(result.summary, isNotEmpty);
        expect(check.policyNotes, isNotNull);
        if (s.answers['want_price'] == true) {
          final priceJson = check.priceJson;
          if (priceJson == null) {
            // ignore: avoid_print
            print('Không ước giá được (cả hai lần gọi đều lỗi) — chấp nhận.');
          } else {
            final price = PriceEstimate.fromJson(priceJson);
            // ignore: avoid_print
            print(
              'Giá: ${price.low} – ${price.high} ${price.currency}, '
              'grounded=${price.grounded}, nguồn=${price.sources.length}, '
              'cơ sở="${price.basis}"',
            );
          }
        }
        if (i < scenarios.length - 1) {
          await Future<void>.delayed(_pauseBetween);
        }
      },
      timeout: const Timeout(Duration(minutes: 4)),
      skip:
          skipAll ??
          (imageMissing
              ? 'Thiếu ảnh ${s.slots.values.toSet().join(', ')} trong $imagesDir'
              : null),
    );
  }
}

class _Key extends MemoryKeyStore implements SecureKeyStore {
  _Key(super.value);
}

Future<Database> _openAppDb() async {
  sqfliteFfiInit();
  return AppDatabase.open(
    factory: databaseFactoryFfi,
    path: inMemoryDatabasePath,
  );
}
