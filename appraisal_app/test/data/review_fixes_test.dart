import 'dart:io';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/ai_access.dart';
import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/chat_repository.dart';
import 'package:appraisal_app/data/chat_service.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

void main() {
  late Database db;
  late Directory support;
  late ItemRepository repo;
  late PhotoStore store;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('review_fix_');
    store = PhotoStore(() async => support);
    repo = ItemRepository(db: db, photos: store);
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Future<String> seedDone() async {
    final d = await repo.createDraft('plant');
    await repo.saveAnalysis(
      checkId: d.check.id,
      identifyJson: {
        'isAnalyzable': true,
        'categoryId': 'plant',
        'name': 'Cây',
        'identifyConfidence': 90,
        'possiblyDangerous': false,
        'keyFeatures': <String>[],
      },
      resultJson: {'summary': 's', 'confidence': 80, 'photoIds': <String>[]},
      policyNotes: const [],
      model: 'm',
      promptVersion: 'v',
    );
    return d.item.id;
  }

  test(
    'startRecheck: bấm hai lần gần như đồng thời → chỉ một lượt nháp',
    () async {
      final itemId = await seedDone();
      final results = await Future.wait([
        repo.startRecheck(itemId),
        repo.startRecheck(itemId),
        repo.startRecheck(itemId),
      ]);
      expect(results.map((c) => c.id).toSet(), hasLength(1));
      final checks = await repo.checksOfItem(itemId);
      expect(checks, hasLength(2)); // 1 lượt xong + đúng 1 nháp
    },
  );

  group('chat: ảnh đính kèm tất cả-hoặc-không', () {
    late ChatService svc;
    late ChatRepository chats;

    setUp(() {
      chats = ChatRepository(db: db);
      svc = ChatService(
        items: repo,
        chats: chats,
        photos: store,
        categories: CategoryRepository(
          () => File('assets/categories/categories.json').readAsString(),
        ),
        client: fakeGeminiClient(FakeAdapter([FakeReply.text('x')])),
        access: AiAccess(
          keys: MemoryKeyStore('K'),
          onboarding: FakeOnboardingRepository(accepted: true),
        ),
        processor: const ImageProcessor(),
        settings: () => const AiSettings(model: 'm'),
      );
    });

    int filesOnDisk() {
      final dir = Directory('${support.path}/items');
      if (!dir.existsSync()) return 0;
      return dir.listSync(recursive: true).whereType<File>().length;
    }

    test(
      '[ảnh tốt, ảnh hỏng] → không lưu file, không lưu ảnh DB, không lưu tin',
      () async {
        final itemId = await seedDone();
        final good = ImageFixtures.jpg(
          ImageFixtures.checker(width: 300, height: 300),
        );
        final bad = good.sublist(0, 10);
        await expectLater(
          svc.addUserMessage(itemId, 'hỏi', rawPhotos: [good, bad]),
          throwsA(isA<AiException>()),
        );
        expect(filesOnDisk(), 0);
        expect(await repo.photosOfItem(itemId), isEmpty);
        expect(await chats.messages(itemId), isEmpty);
      },
    );

    test('[ảnh hỏng, ảnh tốt] cũng không để lại gì', () async {
      final itemId = await seedDone();
      final good = ImageFixtures.jpg(
        ImageFixtures.checker(width: 300, height: 300),
      );
      await expectLater(
        svc.addUserMessage(
          itemId,
          'hỏi',
          rawPhotos: [good.sublist(0, 10), good],
        ),
        throwsA(isA<AiException>()),
      );
      expect(filesOnDisk(), 0);
      expect(await repo.photosOfItem(itemId), isEmpty);
    });

    test('addPhotos: lỗi DB giữa chừng → mọi file đã ghi bị dọn', () async {
      final itemId = await seedDone();
      final checkId = (await repo.getItem(itemId))!.latestCheckId!;
      final photo = (
        bytes: ImageFixtures.jpg(ImageFixtures.checker(width: 50, height: 50)),
        width: 50,
        height: 50,
        quality: ImageQuality.unknown,
      );
      await db.execute('DROP TABLE check_photos');
      await expectLater(
        repo.addPhotos(checkId: checkId, photos: [photo, photo]),
        throwsA(anything),
      );
      expect(filesOnDisk(), 0);
    });

    test('hai ảnh tốt → cả hai được lưu một lần', () async {
      final itemId = await seedDone();
      final good = ImageFixtures.jpg(
        ImageFixtures.checker(width: 300, height: 300),
      );
      final m = await svc.addUserMessage(
        itemId,
        'hỏi',
        rawPhotos: [good, good],
      );
      expect(m.photoIds, hasLength(2));
      expect(filesOnDisk(), 2);
      final photos = await repo.photosOfItem(itemId);
      expect(photos.map((p) => p.sortOrder).toSet(), hasLength(2));
    });
  });
}
