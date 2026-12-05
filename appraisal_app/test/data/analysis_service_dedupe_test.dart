import 'dart:convert';
import 'dart:io';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

void main() {
  test('analyze trùng cho cùng checkId dùng chung một lần chạy', () async {
    final db = await openTestDb();
    final support = await Directory.systemTemp.createTemp('dedupe_');
    addTearDown(() async {
      await db.close();
      await support.delete(recursive: true);
    });
    final store = PhotoStore(() async => support);
    final repo = ItemRepository(db: db, photos: store);
    final draft = await repo.createDraft('plant');
    await repo.addPhoto(
      checkId: draft.check.id,
      slotId: 'whole',
      jpegBytes: ImageFixtures.jpg(ImageFixtures.checker()),
      width: 1200,
      height: 900,
      quality: ImageQuality.unknown,
    );
    final adapter = FakeAdapter([
      FakeReply.text(
        jsonEncode({
          'isAnalyzable': true,
          'categoryId': 'plant',
          'name': 'Cây',
          'identifyConfidence': 90,
          'possiblyDangerous': false,
        }),
      ),
      FakeReply.text(
        jsonEncode({
          'summary': 's',
          'confidence': 80,
          'health': {'status': 'healthy', 'urgency': 'none'},
          'care': {'tips': <String>[], 'warnings': <String>[]},
        }),
      ),
    ]);
    final svc = AnalysisService(
      items: repo,
      photos: store,
      categories: CategoryRepository(
        () => File('assets/categories/categories.json').readAsString(),
      ),
      client: fakeGeminiClient(adapter),
      keys: MemoryKeyStore('K'),
      onboarding: FakeOnboardingRepository(accepted: true),
      processor: const ImageProcessor(),
      settings: () => const AiSettings(model: 'm'),
    );

    final a = svc.analyze(draft.check.id);
    final b = svc.analyze(draft.check.id);
    final results = await Future.wait([a, b]);
    expect(results.every((r) => !r.isRejected), isTrue);
    expect(
      adapter.requests,
      hasLength(2),
    ); // 1 nhận dạng + 1 phân tích, không gấp đôi

    // Sau khi xong, gọi lại được (không kẹt trong bảng đang chạy).
    adapter.replies
      ..clear()
      ..add(
        FakeReply.text(
          jsonEncode({
            'summary': 's2',
            'confidence': 80,
            'health': {'status': 'healthy', 'urgency': 'none'},
            'care': {'tips': <String>[], 'warnings': <String>[]},
          }),
        ),
      );
    await svc.analyze(draft.check.id);
    expect(adapter.requests, hasLength(3));
  });
}
