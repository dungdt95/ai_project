import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/core/image/image_picker_service.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/capture/capture_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

/// Kiểm thử tích hợp: controller + repository thật + SQLite ffi + file thật.
void main() {
  late Database db;
  late Directory support;
  late ItemRepository repo;
  late FakeImagePickerService picker;
  late ProviderContainer container;

  ProviderContainer makeContainer() => ProviderContainer(
    overrides: [
      itemRepositoryProvider.overrideWithValue(repo),
      categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
      imagePickerServiceProvider.overrideWithValue(picker),
    ],
  );

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('capture_ctrl_');
    repo = ItemRepository(db: db, photos: PhotoStore(() async => support));
    picker = FakeImagePickerService();
    container = makeContainer();
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    await support.delete(recursive: true);
  });

  test(
    'nháp được lưu: ảnh (đã xoá EXIF) và câu trả lời còn nguyên khi mở lại',
    () async {
      final draft = await repo.createDraft('c1');
      final provider = captureControllerProvider(draft.check.id);
      container.listen(provider, (_, _) {});
      await container.read(provider.future);
      final controller = container.read(provider.notifier);

      picker.result = ImageFixtures.jpgWithGps(
        ImageFixtures.checker(width: 2600, height: 1800, cell: 40),
      );
      expect(
        await controller.pickPhoto(slotId: 's1', source: PickSource.camera),
        isNull,
      );
      controller.setAnswer('q_choice', 'a');
      controller.setAnswer('q_text', 'tưới 2 lần/tuần', debounce: true);

      // Rời màn trước khi hết thời gian chờ: phải ghi nốt câu trả lời đang chờ.
      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      container = makeContainer();
      final reopened = await container.read(provider.future);
      expect(reopened.answers, {'q_choice': 'a', 'q_text': 'tưới 2 lần/tuần'});
      final photo = reopened.photoForSlot('s1')!;
      expect(reopened.missingRequired, 0);
      expect(photo.width, 2048);

      final file = File(
        p.join(support.path, 'items', draft.item.id, photo.fileName),
      );
      final stored = img.decodeJpg(await file.readAsBytes())!;
      expect(stored.exif.isEmpty, isTrue);
      expect(stored.width, 2048);
    },
  );

  test('chụp lại thay ảnh cũ trong cùng ô và xoá file cũ', () async {
    final draft = await repo.createDraft('c1');
    final provider = captureControllerProvider(draft.check.id);
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    final controller = container.read(provider.notifier);
    picker.result = ImageFixtures.jpg(ImageFixtures.sharp());

    await controller.pickPhoto(slotId: 's1', source: PickSource.camera);
    final first = container.read(provider).value!.photoForSlot('s1')!;
    await controller.pickPhoto(
      slotId: 's1',
      source: PickSource.camera,
      replacePhotoId: first.id,
    );
    final state = container.read(provider).value!;
    expect(state.photos.length, 1);
    expect(state.photos.single.id, isNot(first.id));
    final dir = Directory(p.join(support.path, 'items', draft.item.id));
    expect(dir.listSync().length, 1);
  });

  test(
    'ảnh hỏng → thông báo tiếng Việt, không lưu gì, ô hết trạng thái bận',
    () async {
      final draft = await repo.createDraft('c1');
      final provider = captureControllerProvider(draft.check.id);
      container.listen(provider, (_, _) {});
      await container.read(provider.future);
      picker.result = Uint8List.fromList([1, 2, 3]);

      final msg = await container
          .read(provider.notifier)
          .pickPhoto(slotId: 's1', source: PickSource.gallery);
      expect(msg, contains('Không đọc được ảnh'));
      final state = container.read(provider).value!;
      expect(state.photos, isEmpty);
      expect(state.busy, isEmpty);
    },
  );

  test('ảnh gốc cảnh báo chất lượng được lưu cùng ảnh', () async {
    final draft = await repo.createDraft('c1');
    final provider = captureControllerProvider(draft.check.id);
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    picker.result = ImageFixtures.jpg(ImageFixtures.blurry());
    await container
        .read(provider.notifier)
        .pickPhoto(slotId: 's1', source: PickSource.camera);
    final reopenedPhotos = await repo.photosOfCheck(draft.check.id);
    expect(reopenedPhotos.single.quality.hasIssues, isTrue);
  });
}
