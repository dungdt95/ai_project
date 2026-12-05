import 'dart:typed_data';

import 'package:appraisal_app/core/image/image_picker_service.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/capture/capture_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

/// Picker giả có khả năng khôi phục ảnh bị mất (Android huỷ activity).
class LostAwarePicker extends FakeImagePickerService
    implements LostPhotoSource {
  LostPhoto? lost;
  final List<String> events = [];
  String? askedCheck;

  @override
  Future<void> rememberPending({
    required String checkId,
    String? slotId,
  }) async => events.add('remember:$checkId:$slotId');

  @override
  Future<void> clearPending() async => events.add('clear');

  @override
  Future<LostPhoto?> retrieveLost({required String checkId}) async {
    askedCheck = checkId;
    final out = lost;
    lost = null;
    return out;
  }
}

void main() {
  late FakeItemRepository repo;
  late LostAwarePicker picker;
  late String checkId;

  setUp(() async {
    repo = FakeItemRepository();
    picker = LostAwarePicker();
    checkId = (await repo.createDraft('c1')).check.id;
  });

  Future<CaptureState> open() async {
    final c = ProviderContainer(
      overrides: [
        itemRepositoryProvider.overrideWithValue(repo),
        categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
        imagePickerServiceProvider.overrideWithValue(picker),
        imageProcessorProvider.overrideWithValue(FakeImageProcessor()),
      ],
    );
    addTearDown(c.dispose);
    final provider = captureControllerProvider(checkId);
    c.listen(provider, (_, _) {});
    return c.read(provider.future);
  }

  test('ảnh bị mất với ô đã biết → gán đúng ô', () async {
    picker.lost = LostPhoto(Uint8List.fromList([1]), slotId: 's1');
    final state = await open();
    expect(picker.askedCheck, checkId);
    expect(state.photoForSlot('s1'), isNotNull);
    expect(state.extraPhotos, isEmpty);
  });

  test('không biết ô → thành "ảnh khác"', () async {
    picker.lost = LostPhoto(Uint8List.fromList([1]));
    final state = await open();
    expect(state.photos.single.slotId, isNull);
    expect(state.extraPhotos, hasLength(1));
  });

  test('ô không còn tồn tại → "ảnh khác"', () async {
    picker.lost = LostPhoto(Uint8List.fromList([1]), slotId: 'khong_co');
    final state = await open();
    expect(state.photos.single.slotId, isNull);
  });

  test('ô đã có ảnh → không ghi đè, ảnh khôi phục thành "ảnh khác"', () async {
    final first = await open();
    expect(first.photos, isEmpty);
    picker.lost = LostPhoto(Uint8List.fromList([1]), slotId: 's1');
    final a = await open();
    expect(a.photoForSlot('s1'), isNotNull);
    picker.lost = LostPhoto(Uint8List.fromList([2]), slotId: 's1');
    final b = await open();
    expect(b.photos, hasLength(2));
    expect(b.extraPhotos, hasLength(1));
  });

  test('không có ảnh bị mất → không thêm gì', () async {
    final state = await open();
    expect(state.photos, isEmpty);
  });

  test('chụp ghi nhớ ô đang chụp rồi xoá ghi nhớ khi xong', () async {
    final c = ProviderContainer(
      overrides: [
        itemRepositoryProvider.overrideWithValue(repo),
        categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
        imagePickerServiceProvider.overrideWithValue(picker),
        imageProcessorProvider.overrideWithValue(FakeImageProcessor()),
      ],
    );
    addTearDown(c.dispose);
    final provider = captureControllerProvider(checkId);
    c.listen(provider, (_, _) {});
    await c.read(provider.future);
    await c
        .read(provider.notifier)
        .pickPhoto(slotId: 's2', source: PickSource.camera);
    expect(picker.events, ['remember:$checkId:s2', 'clear']);
  });
}
