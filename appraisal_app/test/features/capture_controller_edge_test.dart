import 'dart:async';
import 'dart:io';

import 'package:appraisal_app/core/image/image_picker_service.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/capture/capture_controller.dart';
import 'package:appraisal_app/models/check_photo.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

/// Ghi lại từng lần lưu nháp; có thể giả lập lỗi ghi DB.
class RecordingRepo extends FakeItemRepository {
  final List<Map<String, Object?>> saves = [];
  int failFirst = 0;

  @override
  Future<void> updateContext(
    String checkId,
    Map<String, Object?> answers,
  ) async {
    if (failFirst > 0) {
      failFirst--;
      throw StateError('đĩa đầy');
    }
    saves.add(Map.of(answers));
    await super.updateContext(checkId, answers);
  }
}

/// Bộ xử lý ảnh bị giữ lại cho tới khi test cho phép (kiểm tra trạng thái bận).
class GatedProcessor extends ImageProcessor {
  final Completer<void> gate = Completer<void>();
  int calls = 0;

  @override
  Future<ProcessedPhoto> processPickedPhoto(Uint8List raw) async {
    calls++;
    await gate.future;
    return ProcessedPhoto(
      bytes: raw,
      width: 10,
      height: 10,
      quality: ImageQuality.unknown,
    );
  }
}

class ThrowingProcessor extends ImageProcessor {
  ThrowingProcessor(this.error);

  final Object error;

  @override
  Future<ProcessedPhoto> processPickedPhoto(Uint8List raw) async => throw error;
}

class ThrowingPicker implements ImagePickerService {
  ThrowingPicker(this.error);

  final Object error;

  @override
  Future<Uint8List?> pick(PickSource source) async => throw error;
}

class AddFailsRepo extends FakeItemRepository {
  @override
  Future<CheckPhoto> addPhoto({
    required String checkId,
    String? slotId,
    required Uint8List jpegBytes,
    required int width,
    required int height,
    required ImageQuality quality,
  }) async => throw StateError('DB khoá');
}

/// Kho ảnh không xoá được file (ví dụ file đang bị khoá).
class StuckFileStore extends PhotoStore {
  StuckFileStore(super.supportDir);

  @override
  Future<void> deletePhoto(String itemId, String fileName) async =>
      throw const FileSystemException('file đang bị khoá');
}

void main() {
  group('tự lưu nháp (repository giả, thời gian giả của testWidgets)', () {
    late RecordingRepo repo;
    late ProviderContainer container;
    late String checkId;

    Future<CaptureController> open(
      WidgetTester tester, {
      ImageProcessor? processor,
      ImagePickerService? picker,
    }) async {
      container = ProviderContainer(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
          imageProcessorProvider.overrideWithValue(
            processor ?? FakeImageProcessor(),
          ),
          imagePickerServiceProvider.overrideWithValue(
            picker ?? FakeImagePickerService(),
          ),
        ],
      );
      addTearDown(() {
        // Dispose hai lần phải an toàn.
        try {
          container.dispose();
        } on Object {
          // đã dispose trong test
        }
      });
      final provider = captureControllerProvider(checkId);
      container.listen(provider, (_, _) {});
      await container.read(provider.future);
      return container.read(provider.notifier);
    }

    setUp(() async {
      repo = RecordingRepo();
      checkId = (await repo.createDraft('c1')).check.id;
    });

    testWidgets(
      'gõ chữ liên tiếp: chỉ ghi một lần với giá trị cuối sau 600ms',
      (tester) async {
        final c = await open(tester);
        for (final t in ['t', 'tư', 'tướ', 'tưới']) {
          c.setAnswer('q_text', t, debounce: true);
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(repo.saves, isEmpty, reason: 'chưa đủ 600ms kể từ phím cuối');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        expect(repo.saves, [
          {'q_text': 'tưới'},
        ]);
        // Không còn timer treo: thêm thời gian không sinh thêm lần ghi.
        await tester.pump(const Duration(seconds: 5));
        expect(repo.saves, hasLength(1));
      },
    );

    testWidgets('đổi lựa chọn (không debounce) ghi ngay, kèm chữ đang chờ', (
      tester,
    ) async {
      final c = await open(tester);
      c.setAnswer('q_text', 'ghi chú', debounce: true);
      c.setAnswer('q_choice', 'a');
      await tester.pump();
      expect(repo.saves, [
        {'q_text': 'ghi chú', 'q_choice': 'a'},
      ]);
      await tester.pump(const Duration(seconds: 2));
      expect(repo.saves, hasLength(1), reason: 'timer cũ phải bị huỷ');
    });

    testWidgets('dispose khi đang chờ debounce: vẫn ghi nốt đúng một lần', (
      tester,
    ) async {
      final c = await open(tester);
      c.setAnswer('q_text', 'chưa kịp lưu', debounce: true);
      expect(repo.saves, isEmpty);
      container.dispose();
      await tester.pump();
      expect(repo.saves, [
        {'q_text': 'chưa kịp lưu'},
      ]);
      await tester.pump(const Duration(seconds: 2));
      expect(repo.saves, hasLength(1));
    });

    testWidgets('dispose khi không có thay đổi: không ghi gì', (tester) async {
      await open(tester);
      container.dispose();
      await tester.pump(const Duration(seconds: 2));
      expect(repo.saves, isEmpty);
    });

    testWidgets('dispose sau khi đã flush: không ghi lại lần nữa', (
      tester,
    ) async {
      final c = await open(tester);
      c.setAnswer('q_choice', 'a');
      await tester.pump();
      container.dispose();
      await tester.pump();
      expect(repo.saves, hasLength(1));
    });

    testWidgets('bỏ chọn hết câu multi → khoá bị xoá khỏi nháp', (
      tester,
    ) async {
      final c = await open(tester);
      c.setAnswer('q_multi', ['x', 'y']);
      c.setAnswer('q_multi', ['y']);
      c.setAnswer('q_multi', <String>[]);
      await tester.pump();
      expect(repo.saves, [
        {
          'q_multi': ['x', 'y'],
        },
        {
          'q_multi': ['y'],
        },
        <String, Object?>{},
      ]);
      final state = container.read(captureControllerProvider(checkId)).value!;
      expect(state.answers.containsKey('q_multi'), isFalse);
      expect(state.answeredCount, 0);
    });

    testWidgets('chữ chỉ có khoảng trắng/xuống dòng coi như chưa trả lời', (
      tester,
    ) async {
      final c = await open(tester);
      c.setAnswer('q_text', 'x');
      c.setAnswer('q_text', '  \n\t ');
      await tester.pump();
      expect(repo.saves.last, isEmpty);
    });

    testWidgets('bool false vẫn là một câu trả lời hợp lệ (không bị xoá)', (
      tester,
    ) async {
      final c = await open(tester);
      c.setAnswer('q_bool', false);
      await tester.pump();
      expect(repo.saves.last, {'q_bool': false});
    });

    testWidgets('lỗi ghi DB không làm hỏng các lần lưu sau', (tester) async {
      repo.failFirst = 1;
      final c = await open(tester);
      c.setAnswer('q_choice', 'a'); // lần này lỗi
      c.setAnswer('q_choice', 'b'); // lần này phải vẫn được ghi
      await tester.pump();
      await tester.pump();
      expect(repo.saves, [
        {'q_choice': 'b'},
      ]);
      expect(
        container.read(captureControllerProvider(checkId)).hasError,
        isFalse,
      );
    });

    testWidgets(
      'nhiều lần lưu liên tiếp giữ đúng thứ tự (giá trị cuối thắng)',
      (tester) async {
        final c = await open(tester);
        for (var i = 0; i < 10; i++) {
          c.setAnswer('q_text', 'v$i');
        }
        await tester.pump();
        expect(repo.saves.map((m) => m['q_text']), [
          for (var i = 0; i < 10; i++) 'v$i',
        ]);
        expect(repo.lastContext, {'q_text': 'v9'});
      },
    );

    testWidgets('trạng thái bận trong lúc xử lý ảnh; bấm lần hai bị bỏ qua', (
      tester,
    ) async {
      final processor = GatedProcessor();
      final picker = FakeImagePickerService();
      final c = await open(tester, processor: processor, picker: picker);
      final provider = captureControllerProvider(checkId);

      final first = c.pickPhoto(slotId: 's1', source: PickSource.camera);
      await tester.pump();
      expect(container.read(provider).value!.busy, {'s1'});

      final second = await c.pickPhoto(slotId: 's1', source: PickSource.camera);
      expect(second, isNull);
      expect(picker.calls, hasLength(1), reason: 'không mở camera lần hai');
      expect(processor.calls, 1);

      processor.gate.complete();
      expect(await first, isNull);
      final state = container.read(provider).value!;
      expect(state.busy, isEmpty);
      expect(state.photos, hasLength(1));
    });

    testWidgets('ô khác vẫn chụp được khi một ô đang bận', (tester) async {
      final processor = GatedProcessor();
      final c = await open(tester, processor: processor);
      final provider = captureControllerProvider(checkId);
      final a = c.pickPhoto(slotId: 's1', source: PickSource.camera);
      final b = c.pickPhoto(slotId: 's2', source: PickSource.camera);
      await tester.pump();
      expect(container.read(provider).value!.busy, {'s1', 's2'});
      processor.gate.complete();
      await Future.wait([a, b]);
      expect(container.read(provider).value!.photos, hasLength(2));
      expect(container.read(provider).value!.busy, isEmpty);
    });

    testWidgets('PlatformException từ camera → thông báo quyền truy cập, '
        'không bận kẹt', (tester) async {
      final c = await open(
        tester,
        picker: ThrowingPicker(PlatformException(code: 'camera_access_denied')),
      );
      final msg = await c.pickPhoto(slotId: 's1', source: PickSource.camera);
      expect(msg, contains('camera'));
      expect(msg, contains('quyền'));
      final state = container.read(captureControllerProvider(checkId)).value!;
      expect(state.busy, isEmpty);
      expect(state.photos, isEmpty);
    });

    testWidgets('lỗi xử lý ảnh có thông điệp → trả nguyên thông điệp', (
      tester,
    ) async {
      final c = await open(
        tester,
        processor: ThrowingProcessor(
          const ImageProcessingException('Không đọc được ảnh. Thử ảnh khác.'),
        ),
      );
      final msg = await c.pickPhoto(slotId: 's1', source: PickSource.gallery);
      expect(msg, 'Không đọc được ảnh. Thử ảnh khác.');
      expect(
        container.read(captureControllerProvider(checkId)).value!.busy,
        isEmpty,
      );
    });

    testWidgets('lỗi bất ngờ khi xử lý ảnh → thông báo tiếng Việt chung, '
        'không rò rỉ chi tiết kỹ thuật', (tester) async {
      final c = await open(
        tester,
        processor: ThrowingProcessor(StateError('chi tiết nội bộ')),
      );
      final msg = await c.pickPhoto(slotId: 's1', source: PickSource.gallery);
      expect(msg, 'Không lưu được ảnh. Hãy thử lại.');
      expect(msg, isNot(contains('nội bộ')));
      expect(
        container.read(captureControllerProvider(checkId)).value!.busy,
        isEmpty,
      );
    });

    testWidgets('ghi DB ảnh lỗi: ảnh cũ trong ô được giữ, ô hết bận', (
      tester,
    ) async {
      // Ảnh cũ có sẵn trong repo giả; addPhoto mới sẽ lỗi.
      final failing = AddFailsRepo();
      final draft = await failing.createDraft('c1');
      failing.photos[draft.check.id] = [
        CheckPhoto(
          id: 'old',
          checkId: draft.check.id,
          slotId: 's1',
          fileName: 'old.jpg',
          width: 1,
          height: 1,
          quality: ImageQuality.unknown,
          sortOrder: 0,
          createdAt: 1,
        ),
      ];
      final c2 = ProviderContainer(
        overrides: [
          itemRepositoryProvider.overrideWithValue(failing),
          categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
          imageProcessorProvider.overrideWithValue(FakeImageProcessor()),
          imagePickerServiceProvider.overrideWithValue(
            FakeImagePickerService(),
          ),
        ],
      );
      addTearDown(c2.dispose);
      final provider = captureControllerProvider(draft.check.id);
      c2.listen(provider, (_, _) {});
      await c2.read(provider.future);
      final msg = await c2
          .read(provider.notifier)
          .pickPhoto(
            slotId: 's1',
            source: PickSource.camera,
            replacePhotoId: 'old',
          );
      expect(msg, isNotNull);
      final state = c2.read(provider).value!;
      expect(state.photos.single.id, 'old');
      expect(state.busy, isEmpty);
    });
  });

  group('lượt kiểm tra / hồ sơ / danh mục không hợp lệ', () {
    Future<Object> failureOf(
      FakeItemRepository repo,
      String checkId, {
      String category = 'c1',
    }) async {
      final c = ProviderContainer(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
        ],
      );
      addTearDown(c.dispose);
      final provider = captureControllerProvider(checkId);
      c.listen(provider, (_, _) {});
      try {
        await c.read(provider.future);
      } on Object catch (e) {
        return e;
      }
      fail('mong đợi lỗi');
    }

    test('check đã bị xoá → DataFormatException tiếng Việt', () async {
      final repo = FakeItemRepository();
      final d = await repo.createDraft('c1');
      repo.checks.remove(d.check.id);
      final e = await failureOf(repo, d.check.id);
      expect(e, isA<DataFormatException>());
      expect((e as DataFormatException).message, contains('đã bị xoá'));
    });

    test('check còn nhưng hồ sơ đã mất → lỗi tiếng Việt', () async {
      final repo = FakeItemRepository();
      final d = await repo.createDraft('c1');
      repo.items.remove(d.item.id);
      final e = await failureOf(repo, d.check.id);
      expect(e, isA<DataFormatException>());
      expect((e as DataFormatException).message, contains('hồ sơ'));
    });

    test('danh mục của hồ sơ không còn trong catalog → lỗi nêu id', () async {
      final repo = FakeItemRepository();
      final d = await repo.createDraft('da_xoa_khoi_json');
      final e = await failureOf(repo, d.check.id);
      expect(e, isA<DataFormatException>());
      expect((e as DataFormatException).message, contains('da_xoa_khoi_json'));
    });

    test('catalog tải lỗi → lỗi lan ra (màn hình hiện Thử lại)', () async {
      final repo = FakeItemRepository();
      final d = await repo.createDraft('c1');
      final c = ProviderContainer(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith(
            (ref) async => throw const DataFormatException('JSON hỏng'),
          ),
        ],
      );
      addTearDown(c.dispose);
      final provider = captureControllerProvider(d.check.id);
      c.listen(provider, (_, _) {});
      await expectLater(
        c.read(provider.future),
        throwsA(isA<DataFormatException>()),
      );
    });

    test(
      'setAnswer/pickPhoto khi chưa tải xong hoặc lỗi: không ném lỗi',
      () async {
        final repo = FakeItemRepository();
        final c = ProviderContainer(
          overrides: [
            itemRepositoryProvider.overrideWithValue(repo),
            categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
          ],
        );
        addTearDown(c.dispose);
        final provider = captureControllerProvider('khong_co');
        c.listen(provider, (_, _) {});
        await expectLater(c.read(provider.future), throwsA(anything));
        final notifier = c.read(provider.notifier);
        notifier.setAnswer('q', 'x');
        expect(
          await notifier.pickPhoto(slotId: 's1', source: PickSource.camera),
          isNull,
        );
      },
    );
  });

  group('tích hợp với DB + file thật khi xoá file thất bại', () {
    late Database db;
    late Directory support;
    late ItemRepository repo;
    late ProviderContainer container;
    late FakeImagePickerService picker;

    setUp(() async {
      db = await openTestDb();
      support = await Directory.systemTemp.createTemp('capture_edge_');
      picker = FakeImagePickerService()
        ..result = ImageFixtures.jpg(ImageFixtures.sharp());
      repo = ItemRepository(
        db: db,
        photos: StuckFileStore(() async => support),
      );
      container = ProviderContainer(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
          imagePickerServiceProvider.overrideWithValue(picker),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
      await support.delete(recursive: true);
    });

    // Lưu ý: StuckFileStore chỉ ném khi xoá; ghi file vẫn bình thường.
    test('chụp lại: file cũ không xoá được thì UI vẫn phản ánh đúng DB '
        '(không hiện ảnh ma đã bị xoá khỏi DB)', () async {
      final draft = await repo.createDraft('c1');
      final provider = captureControllerProvider(draft.check.id);
      container.listen(provider, (_, _) {});
      await container.read(provider.future);
      final c = container.read(provider.notifier);

      await c.pickPhoto(slotId: 's1', source: PickSource.camera);
      final old = container.read(provider).value!.photoForSlot('s1')!;
      await c.pickPhoto(
        slotId: 's1',
        source: PickSource.camera,
        replacePhotoId: old.id,
      );

      final inDb = (await repo.photosOfCheck(draft.check.id)).map((p) => p.id);
      final inUi = container.read(provider).value!.photos.map((p) => p.id);
      expect(inUi.toList(), inDb.toList());
      expect(inUi, isNot(contains(old.id)));
    });

    test('xoá ảnh: file không xoá được thì UI vẫn phản ánh đúng DB', () async {
      final draft = await repo.createDraft('c1');
      final provider = captureControllerProvider(draft.check.id);
      container.listen(provider, (_, _) {});
      await container.read(provider.future);
      final c = container.read(provider.notifier);
      await c.pickPhoto(slotId: 's1', source: PickSource.camera);
      final photo = container.read(provider).value!.photos.single;

      await c.removePhoto(photo.id);

      expect(await repo.photosOfCheck(draft.check.id), isEmpty);
      expect(
        container.read(provider).value!.photos,
        isEmpty,
        reason: 'DB đã xoá dòng ảnh nên UI không được còn hiện ảnh đó',
      );
    });
  });
}
