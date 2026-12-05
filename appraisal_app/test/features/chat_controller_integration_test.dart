import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/image/image_picker_service.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/ai_access.dart';
import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/chat_repository.dart';
import 'package:appraisal_app/data/chat_service.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/chat/chat_controller.dart';
import 'package:appraisal_app/models/chat_message.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

/// Adapter treo cho tới khi bị huỷ (mô phỏng AI chậm), rồi ném lỗi huỷ như Dio thật.
class _HangingAdapter implements HttpClientAdapter {
  int requests = 0;

  /// Hoàn tất khi request đầu tiên tới adapter: để test chờ theo sự kiện thay vì
  /// đoán thời gian (DB sqflite_ffi chạy I/O thật nên số lần nhường vòng lặp không cố định).
  final Completer<void> requested = Completer<void>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    if (!requested.isCompleted) requested.complete();
    await cancelFuture;
    throw DioException.requestCancelled(requestOptions: options, reason: 'huỷ');
  }

  @override
  void close({bool force = false}) {}
}

/// `ChatController` chạy trên ChatService + SQLite thật (in-memory) + Dio giả:
/// kiểm tra luồng gửi / lỗi / Gửi lại / huỷ / ảnh đính kèm từ đầu đến cuối.
void main() {
  late Database db;
  late Directory support;
  late ItemRepository items;
  late ChatRepository chats;
  late PhotoStore store;
  late String itemId;
  late ProviderContainer container;
  late FakeAdapter fake;
  late FakeImagePickerService picker;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('chat_ctrl_');
    store = PhotoStore(() async => support);
    items = ItemRepository(db: db, photos: store);
    chats = ChatRepository(db: db);
    final d = await items.createDraft('plant');
    await items.saveAnalysis(
      checkId: d.check.id,
      identifyJson: {
        'isAnalyzable': true,
        'categoryId': 'plant',
        'name': 'Trầu bà',
        'identifyConfidence': 90,
        'possiblyDangerous': false,
        'keyFeatures': <String>[],
      },
      resultJson: {'summary': 'Ổn', 'confidence': 80, 'photoIds': <String>[]},
      policyNotes: const [],
      model: 'm',
      promptVersion: 'v',
    );
    itemId = d.item.id;
    picker = FakeImagePickerService()
      ..result = ImageFixtures.jpg(
        ImageFixtures.checker(width: 300, height: 300),
      );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    await support.delete(recursive: true);
  });

  ChatService service(HttpClientAdapter adapter) {
    final client = GeminiClient(
      GeminiClient.createDio()..httpClientAdapter = adapter,
      delay: (_) async {},
    );
    return ChatService(
      items: items,
      chats: chats,
      photos: store,
      categories: CategoryRepository(
        () => File('assets/categories/categories.json').readAsString(),
      ),
      client: client,
      access: AiAccess(
        keys: MemoryKeyStore('KEY-SECRET'),
        onboarding: FakeOnboardingRepository(accepted: true),
      ),
      processor: const ImageProcessor(),
      settings: () => const AiSettings(model: 'gemini-test'),
    );
  }

  Future<ChatController> start(ChatService svc) async {
    container = ProviderContainer(
      overrides: [
        chatServiceProvider.overrideWithValue(svc),
        itemRepositoryProvider.overrideWithValue(items),
        imagePickerServiceProvider.overrideWithValue(picker),
      ],
    );
    final p = chatControllerProvider(itemId);
    container.listen(p, (_, _) {});
    await container.read(p.future);
    return container.read(p.notifier);
  }

  ChatState state() => container.read(chatControllerProvider(itemId)).value!;

  test(
    'lỗi 500 → còn tin người dùng + "Gửi lại" → thành công, không nhân đôi tin',
    () async {
      fake = FakeAdapter([FakeReply(500, '{}'), FakeReply.text('Đã được.')]);
      final c = await start(service(fake));

      await c.send('Câu hỏi');
      expect(state().sending, isFalse);
      expect(state().error, isNotNull);
      expect(state().hasUnanswered, isTrue);
      expect(state().messages.map((m) => m.role), [ChatRole.user]);

      await c.retry();
      expect(state().error, isNull);
      expect(state().messages.map((m) => m.role), [
        ChatRole.user,
        ChatRole.model,
      ]);
      expect(state().messages.last.text, 'Đã được.');
      expect(await chats.messages(itemId), hasLength(2));
    },
  );

  test('retry khi không có tin chờ trả lời: không làm gì', () async {
    fake = FakeAdapter([FakeReply.text('x')]);
    final c = await start(service(fake));
    await c.retry();
    expect(fake.requests, isEmpty);
  });

  test('huỷ giữa chừng: dừng spinner, giữ tin người dùng, báo "Đã huỷ"; còn tin chờ trả lời (hiện "Gửi lại")', () async {
    final hang = _HangingAdapter();
    final c = await start(service(hang));
    final sending = c.send('Hỏi lâu');
    await hang.requested.future;
    expect(state().sending, isTrue);
    expect(hang.requests, 1);

    c.cancel();
    await sending;
    expect(state().sending, isFalse);
    expect(state().error, contains('Đã huỷ'));
    expect(state().messages.map((m) => m.role), [ChatRole.user]);
    expect(state().hasUnanswered, isTrue);
  });

  test(
    'bấm gửi hai lần liên tiếp khi đang gửi: chỉ một tin, một request',
    () async {
      final hang = _HangingAdapter();
      final c = await start(service(hang));
      final first = c.send('Một');
      await hang.requested.future;
      await c.send('Hai (bấm lần nữa)');
      expect(hang.requests, 1);
      c.cancel();
      await first;
      expect((await chats.messages(itemId)).map((m) => m.text), ['Một']);
    },
  );

  test('xoá cuộc trò chuyện khi đang gửi bị bỏ qua', () async {
    final hang = _HangingAdapter();
    final c = await start(service(hang));
    final sending = c.send('Hỏi');
    await hang.requested.future;
    await c.clear();
    c.cancel();
    await sending;
    expect(await chats.messages(itemId), hasLength(1));
  });

  test('ảnh đính kèm: tối đa 2; gửi xong xoá vùng chờ, ảnh lưu vào hồ sơ và hiện trong photoFiles', () async {
    fake = FakeAdapter([FakeReply.text('Nhìn ổn.')]);
    final c = await start(service(fake));
    expect(await c.addDraftPhoto(PickSource.gallery), isNull);
    expect(await c.addDraftPhoto(PickSource.camera), isNull);
    expect(await c.addDraftPhoto(PickSource.gallery), contains('2 ảnh'));
    expect(state().drafts, hasLength(2));
    c.removeDraft(5); // chỉ số lạ: bỏ qua
    c.removeDraft(-1);
    expect(state().drafts, hasLength(2));

    await c.send('Xem ảnh');
    expect(state().drafts, isEmpty);
    final user = state().messages.first;
    expect(user.photoIds, hasLength(2));
    expect(state().photoFiles.keys, containsAll(user.photoIds));
    expect(await items.photosOfItem(itemId), hasLength(2));
  });

  test(
    'gửi thất bại ở bước lưu (câu hỏi rỗng): giữ ảnh chờ, không gọi AI',
    () async {
      fake = FakeAdapter([FakeReply.text('x')]);
      final c = await start(service(fake));
      await c.addDraftPhoto(PickSource.gallery);
      await c.send('   ');
      expect(state().error, contains('nhập câu hỏi'));
      expect(state().drafts, hasLength(1));
      expect(fake.requests, isEmpty);
      expect(await chats.messages(itemId), isEmpty);
    },
  );

  test('người dùng huỷ chọn ảnh → không có ảnh chờ, không lỗi', () async {
    fake = FakeAdapter([FakeReply.text('x')]);
    final c = await start(service(fake));
    picker.result = null; // người dùng huỷ chọn
    expect(await c.addDraftPhoto(PickSource.gallery), isNull);
    expect(state().drafts, isEmpty);
  });

  test(
    'câu trả lời vi phạm an toàn: tin ẩn hiển thị, bản gốc không nằm trong DB',
    () async {
      fake = FakeAdapter([FakeReply.text('Lá này ăn được, nấu canh.')]);
      final c = await start(service(fake));
      await c.send('Dùng làm gì?');
      expect(state().messages.last.isHidden, isTrue);
      final raw = await db.query('chat_messages');
      expect(raw.any((r) => '${r['text']}'.contains('nấu canh')), isFalse);
    },
  );
}
