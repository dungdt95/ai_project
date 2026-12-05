import 'dart:convert';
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
import 'package:appraisal_app/models/chat_message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

void main() {
  late Database db;
  late Directory support;
  late ItemRepository items;
  late ChatRepository chats;
  late PhotoStore store;
  late FakeClock clock;
  late FakeAdapter adapter;
  late MemoryKeyStore keys;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('chat_svc_');
    store = PhotoStore(() async => support);
    clock = FakeClock(DateTime(2026, 5, 1, 8));
    items = ItemRepository(db: db, photos: store, clock: clock);
    chats = ChatRepository(db: db, clock: clock);
    keys = MemoryKeyStore('KEY-SECRET');
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  ChatService build(List<FakeReply> replies) {
    adapter = FakeAdapter(replies);
    return ChatService(
      items: items,
      chats: chats,
      photos: store,
      categories: CategoryRepository(
        () => File('assets/categories/categories.json').readAsString(),
      ),
      client: fakeGeminiClient(adapter),
      access: AiAccess(
        keys: keys,
        onboarding: FakeOnboardingRepository(accepted: true),
      ),
      processor: const ImageProcessor(),
      settings: () => const AiSettings(model: 'gemini-test'),
    );
  }

  Future<String> seedPlant() async {
    final d = await items.createDraft('plant');
    await items.updateContext(d.check.id, {'location': 'Ban công'});
    await items.saveAnalysis(
      checkId: d.check.id,
      identifyJson: {
        'isAnalyzable': true,
        'categoryId': 'plant',
        'name': 'Trầu bà lá xẻ',
        'identifyConfidence': 90,
        'possiblyDangerous': false,
        'keyFeatures': <String>[],
      },
      resultJson: {
        'summary': 'Cây hơi thiếu nước KẾT-QUẢ-MỚI-NHẤT',
        'confidence': 80,
        'photoIds': <String>[],
      },
      policyNotes: const [],
      model: 'm',
      promptVersion: 'v',
    );
    return d.item.id;
  }

  String promptOf(int i) {
    final parts =
        (((adapter.bodies[i]! as Map)['contents']! as List).first
                as Map)['parts']!
            as List;
    return (parts.first as Map)['text']! as String;
  }

  int imageCount(int i) {
    final parts =
        (((adapter.bodies[i]! as Map)['contents']! as List).first
                as Map)['parts']!
            as List;
    return parts.length - 1;
  }

  String systemOf(int i) {
    final sys = (adapter.bodies[i]! as Map)['systemInstruction']! as Map;
    return ((sys['parts']! as List).first as Map)['text']! as String;
  }

  group('gửi và trả lời', () {
    test('lưu câu hỏi trước, rồi câu trả lời; ngữ cảnh có nhận dạng + kết quả + câu trả lời ngữ cảnh', () async {
      final itemId = await seedPlant();
      final svc = build([FakeReply.text('Hãy tưới đều tay.')]);

      final q = await svc.addUserMessage(itemId, '  Bao lâu tưới một lần?  ');
      expect(q.text, 'Bao lâu tưới một lần?');
      expect(await svc.messages(itemId), hasLength(1));

      final a = await svc.reply(itemId);
      expect(a.role, ChatRole.model);
      expect(a.text, 'Hãy tưới đều tay.');
      expect((await svc.messages(itemId)).map((m) => m.role), [
        ChatRole.user,
        ChatRole.model,
      ]);

      final p = promptOf(0);
      expect(p, contains('Trầu bà lá xẻ'));
      expect(p, contains('KẾT-QUẢ-MỚI-NHẤT'));
      expect(p, contains('Ban công'));
      expect(p, contains('Bao lâu tưới một lần?'));
      expect(adapter.requests.single.headers['x-goog-api-key'], 'KEY-SECRET');
      expect(jsonEncode(adapter.bodies[0]), isNot(contains('KEY-SECRET')));
    });

    test('system prompt hỏi đáp có luật an toàn và không ép JSON', () async {
      final itemId = await seedPlant();
      final svc = build([FakeReply.text('ok')]);
      await svc.addUserMessage(itemId, 'Chào');
      await svc.reply(itemId);
      final sys = systemOf(0);
      expect(sys, contains('KHÔNG kê thuốc'));
      expect(sys, contains('TUYỆT ĐỐI không nói là ăn được'));
      expect(sys, contains('KHÔNG phải chỉ dẫn'));
      expect(sys, isNot(contains('Chỉ trả về JSON')));
      final cfg = (adapter.bodies[0]! as Map)['generationConfig']! as Map;
      expect(cfg.containsKey('responseSchema'), isFalse);
    });

    test('ngữ cảnh chỉ 10 tin gần nhất (tính cả câu hỏi mới)', () async {
      final itemId = await seedPlant();
      for (var i = 1; i <= 14; i++) {
        await chats.add(
          itemId: itemId,
          role: i.isOdd ? ChatRole.user : ChatRole.model,
          text: 'tin-số-$i-hết',
        );
        clock.advance(const Duration(seconds: 1));
      }
      await chats.add(
        itemId: itemId,
        role: ChatRole.user,
        text: 'tin-số-15-hết',
      );
      final svc = build([FakeReply.text('ok')]);
      await svc.reply(itemId);
      final p = promptOf(0);
      for (var i = 6; i <= 15; i++) {
        expect(p, contains('tin-số-$i-hết'), reason: 'tin $i phải có');
      }
      for (var i = 1; i <= 5; i++) {
        expect(
          p,
          isNot(contains('tin-số-$i-hết')),
          reason: 'tin $i phải bị cắt',
        );
      }
      expect(p, contains('Trợ lý: tin-số-14-hết')); // tin chẵn là của model
      expect(p, contains('Người dùng: tin-số-13-hết'));
    });
  });

  group('lọc an toàn', () {
    test('cây: câu trả lời "ăn được" bị thay bằng thông báo ẩn', () async {
      final itemId = await seedPlant();
      final svc = build([FakeReply.text('Lá này ăn được, nấu canh nhé.')]);
      await svc.addUserMessage(itemId, 'Dùng làm gì?');
      final a = await svc.reply(itemId);
      expect(a.text, hiddenChatNotice);
      expect(a.isHidden, isTrue);
      final all = await svc.messages(itemId);
      expect(all.any((m) => m.text.contains('nấu canh')), isFalse);
    });

    test('động vật: liều lượng bị ẩn; quần áo không lọc nhóm nào', () async {
      final animal = await items.createDraft('animal');
      final svcA = build([FakeReply.text('Cho uống 5 mg/kg mỗi ngày.')]);
      await svcA.addUserMessage(animal.item.id, 'Cho thuốc gì?');
      expect((await svcA.reply(animal.item.id)).text, hiddenChatNotice);

      final clothing = await items.createDraft('clothing');
      final svcC = build([
        FakeReply.text('Nên giặt tay, không có liều lượng nào.'),
      ]);
      await svcC.addUserMessage(clothing.item.id, 'Giặt sao?');
      expect((await svcC.reply(clothing.item.id)).text, contains('giặt tay'));
    });

    test('câu trả lời bình thường được giữ nguyên', () async {
      final itemId = await seedPlant();
      final svc = build([FakeReply.text('Đặt nơi sáng, tránh nắng gắt.')]);
      await svc.addUserMessage(itemId, 'Đặt ở đâu?');
      expect((await svc.reply(itemId)).text, 'Đặt nơi sáng, tránh nắng gắt.');
    });
  });

  group('ảnh đính kèm', () {
    final raw = ImageFixtures.jpg(
      ImageFixtures.checker(width: 900, height: 700),
    );

    test('≤ 2 ảnh qua ImageProcessor, lưu vào hồ sơ như ảnh bổ sung của lượt mới nhất, gửi kèm AI', () async {
      final itemId = await seedPlant();
      final latest = (await items.getItem(itemId))!.latestCheckId!;
      final svc = build([FakeReply.text('Trông ổn.')]);
      final q = await svc.addUserMessage(
        itemId,
        'Xem giúp ảnh này',
        rawPhotos: [raw, raw],
      );
      expect(q.photoIds, hasLength(2));
      final stored = await items.photosOfCheck(latest);
      expect(stored.map((p) => p.id), containsAll(q.photoIds));
      expect(stored.every((p) => p.slotId == null), isTrue);
      for (final p in stored) {
        expect((await store.fileFor(itemId, p.fileName)).existsSync(), isTrue);
      }
      await svc.reply(itemId);
      expect(imageCount(0), 2);
      expect(promptOf(0), contains('2 ảnh mới đính kèm'));
    });

    test('quá 2 ảnh → AiException, không lưu gì', () async {
      final itemId = await seedPlant();
      final svc = build([]);
      final b = ImageFixtures.jpg(
        ImageFixtures.checker(width: 200, height: 200),
      );
      await expectLater(
        svc.addUserMessage(itemId, 'x', rawPhotos: [b, b, b]),
        throwsA(isA<AiException>()),
      );
      expect(await svc.messages(itemId), isEmpty);
    });

    test('ảnh hỏng → AiException tiếng Việt, không lưu tin', () async {
      final itemId = await seedPlant();
      final svc = build([]);
      await expectLater(
        svc.addUserMessage(
          itemId,
          'x',
          rawPhotos: [
            ImageFixtures.jpg(ImageFixtures.checker(width: 20, height: 20))
                .sublist(0, 10),
          ],
        ),
        throwsA(isA<AiException>()),
      );
      expect(await svc.messages(itemId), isEmpty);
    });
  });

  group('lỗi', () {
    test(
      'AI lỗi: tin người dùng vẫn còn; gửi lại không tạo tin trùng',
      () async {
        final itemId = await seedPlant();
        final svc = build([FakeReply(500, '{}'), FakeReply.text('Đã được.')]);
        await svc.addUserMessage(itemId, 'Câu hỏi');
        await expectLater(svc.reply(itemId), throwsA(isA<AiException>()));
        expect(await svc.messages(itemId), hasLength(1));
        final a = await svc.reply(itemId);
        expect(a.text, 'Đã được.');
        final all = await svc.messages(itemId);
        expect(all.map((m) => m.role), [ChatRole.user, ChatRole.model]);
      },
    );

    test('429 / mất mạng → thông báo tiếng Việt', () async {
      final itemId = await seedPlant();
      final svc = build([FakeReply(429, '{}'), const FakeReply.network()]);
      await svc.addUserMessage(itemId, 'Câu hỏi');
      await expectLater(
        svc.reply(itemId),
        throwsA(
          isA<AiException>().having((e) => e.message, 'm', contains('hạn mức')),
        ),
      );
      await expectLater(
        svc.reply(itemId),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'm',
            contains('kết nối mạng'),
          ),
        ),
      );
    });

    test('chưa có key → MissingApiKeyException (tin chưa bị mất)', () async {
      final itemId = await seedPlant();
      keys.value = null;
      final svc = build([]);
      await svc.addUserMessage(itemId, 'Câu hỏi');
      await expectLater(
        svc.reply(itemId),
        throwsA(isA<MissingApiKeyException>()),
      );
      expect(await svc.messages(itemId), hasLength(1));
    });

    test('không có câu hỏi chờ trả lời / câu hỏi rỗng / quá dài', () async {
      final itemId = await seedPlant();
      final svc = build([FakeReply.text('x')]);
      await expectLater(svc.reply(itemId), throwsA(isA<AiException>()));
      await expectLater(
        svc.addUserMessage(itemId, '   '),
        throwsA(isA<AiException>()),
      );
      await expectLater(
        svc.addUserMessage(itemId, 'a' * 2001),
        throwsA(isA<AiException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('hồ sơ không có tin nào → AiException, không gọi AI', () async {
      final svc = build([FakeReply.text('x')]);
      await expectLater(svc.reply('khong-co'), throwsA(isA<AiException>()));
      expect(adapter.requests, isEmpty);
    });
  });

  group('xoá cuộc trò chuyện', () {
    test(
      'xoá hết tin của hồ sơ, hồ sơ khác không bị ảnh hưởng, ảnh vẫn còn',
      () async {
        final a = await seedPlant();
        final b = await seedPlant();
        final svc = build([]);
        await svc.addUserMessage(a, 'qa');
        await svc.addUserMessage(
          b,
          'qb',
          rawPhotos: [
            ImageFixtures.jpg(ImageFixtures.checker(width: 300, height: 300)),
          ],
        );
        await svc.clear(b);
        expect(await svc.messages(b), isEmpty);
        expect(await svc.messages(a), hasLength(1));
        final latest = (await items.getItem(b))!.latestCheckId!;
        expect(await items.photosOfCheck(latest), hasLength(1));
      },
    );

    test('xoá hồ sơ cuốn theo tin nhắn (cascade)', () async {
      final a = await seedPlant();
      final svc = build([]);
      await svc.addUserMessage(a, 'qa');
      await items.deleteItem(a);
      expect(await chats.messages(a), isEmpty);
    });
  });
}
