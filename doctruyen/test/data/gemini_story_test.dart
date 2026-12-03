import 'dart:async';
import 'dart:convert';

import 'package:doctruyen/data/dao/book_dao.dart';
import 'package:doctruyen/data/database/app_database.dart';
import 'package:doctruyen/data/database/migrations.dart';
import 'package:doctruyen/domain/ai/story_bible.dart';
import 'package:doctruyen/services/gemini_story_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('StoryBible', () {
    test('lưu và đọc JSON 5 mục tách biệt', () {
      const b = StoryBible(
        idea: 'Đệ tử ngoại môn nhặt được cổ kính nhân quả',
        setting: 'Cửu Châu đại lục',
        characters: 'Lâm Phong — đệ tử ngoại môn',
        outline: 'Hồi 1: Phế vật quật khởi',
        summary: 'Chương 1: Nhặt được cổ kính',
      );
      final parsed = StoryBible.parse(b.toJsonString());
      expect(parsed.idea, b.idea);
      expect(parsed.setting, b.setting);
      expect(parsed.characters, b.characters);
      expect(parsed.outline, b.outline);
      expect(parsed.summary, b.summary);
    });

    test('văn bản thuần cũ được đưa vào outline; appendChapterSummary nối đúng', () {
      final parsed = StoryBible.parse('Dàn ý cũ dạng text');
      expect(parsed.outline, 'Dàn ý cũ dạng text');
      final next = parsed
          .appendChapterSummary(1, '- Gặp sư phụ')
          .appendChapterSummary(2, '- Đột phá Trúc Cơ');
      expect(next.summary, contains('Chương 1:\n- Gặp sư phụ'));
      expect(next.summary, contains('Chương 2:\n- Đột phá Trúc Cơ'));
    });
  });

  group('Cô lập nhiều bộ truyện AI trong DB', () {
    late AppDatabase db;
    late BookDao dao;
    final now = DateTime(2026, 12, 3, 14);

    setUp(() async {
      db = await AppDatabase.openInMemory();
      dao = BookDao(db);
    });

    tearDown(() => db.close());

    test('2 bộ truyện AI độc lập hoàn toàn về hồ sơ và chương gần nhất', () async {
      const bibleA = StoryBible(
        setting: 'Thế giới Tu Tiên',
        characters: 'Trần Mặc',
        outline: 'Tu luyện thành tiên',
      );
      const bibleB = StoryBible(
        setting: 'Sài Gòn năm 2099',
        characters: 'Thám tử Minh',
        outline: 'Phá án công nghệ cao',
      );
      final idA = await dao.createAiBook(
        title: 'Tiên Đạo',
        aiContext: bibleA.toJsonString(),
        aiStyle: 'Tiên hiệp',
        now: now,
      );
      final idB = await dao.createAiBook(
        title: 'Hồ Sơ 2099',
        aiContext: bibleB.toJsonString(),
        aiStyle: 'Trinh thám',
        now: now,
      );
      await dao.saveAiChapter(
        idA,
        number: 1,
        title: 'Chương 1: Nhập môn',
        content: '# Chương 1: Nhập môn\n\nTrần Mặc bước vào sơn môn.',
      );
      await dao.saveAiChapter(
        idB,
        number: 1,
        title: 'Chương 1: Vụ án đầu tiên',
        content: '# Chương 1: Vụ án đầu tiên\n\nThám tử Minh xem hiện trường.',
      );

      final bookA = (await dao.getBook(idA))!;
      final bookB = (await dao.getBook(idB))!;
      expect(StoryBible.parse(bookA.aiContext).characters, 'Trần Mặc');
      expect(StoryBible.parse(bookB.aiContext).characters, 'Thám tử Minh');

      final recentA = await dao.recentChapters(idA);
      final recentB = await dao.recentChapters(idB);
      expect(recentA.single.content, contains('Trần Mặc'));
      expect(recentA.single.content, isNot(contains('Thám tử Minh')));
      expect(recentB.single.content, contains('Thám tử Minh'));
      expect(recentB.single.content, isNot(contains('Trần Mặc')));
      expect(await dao.nextChapterNumber(idA), 2);
    });

    test('trùng tên truyện AI tự thêm hậu tố không lỗi UNIQUE', () async {
      final id1 = await dao.createAiBook(title: 'Truyện Hay', now: now);
      final id2 = await dao.createAiBook(title: 'Truyện Hay', now: now);
      expect((await dao.getBook(id1))!.title, 'Truyện Hay');
      expect((await dao.getBook(id2))!.title, 'Truyện Hay (2)');
    });

    test('di trú v1 -> v4 thêm đủ cột AI', () async {
      final file = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute(
              'CREATE TABLE books (id INTEGER PRIMARY KEY, title TEXT, source_type TEXT, created_at INTEGER)',
            );
            await d.execute(
              'CREATE TABLE chapters (id INTEGER PRIMARY KEY, book_id INTEGER, number INTEGER, title TEXT, content TEXT)',
            );
            await d.insert('books', {
              'title': 'Cũ',
              'source_type': 'txt',
              'created_at': 1,
            });
          },
        ),
      );
      await Migrations.run(file, 1, 4);
      final row = (await file.query('books')).single;
      expect(row['ai_context'], '');
      expect(row['ai_style'], '');
      await file.close();
    });
  });

  group('GeminiStoryService', () {
    test('parseOutlineResponse tách đúng 4 mục có cấu trúc', () {
      const raw = '''
[TÊN TRUYỆN]
Kiếm Khí Trường Hà

[BỐI CẢNH]
Thế giới kiếm đạo phân chia 9 cảnh giới.

[NHÂN VẬT]
- Hứa Thanh: thiếu niên mồ côi, kiên nghị.

[DÀN Ý]
Hồi 1: Rời thôn. Hồi 2: Nhập kiếm tông.
''';
      final res = GeminiStoryService.parseOutlineResponse(raw);
      expect(res.title, 'Kiếm Khí Trường Hà');
      expect(res.bible.setting, contains('9 cảnh giới'));
      expect(res.bible.characters, contains('Hứa Thanh'));
      expect(res.bible.outline, contains('Nhập kiếm tông'));
    });

    test('refineOutline cập nhật dàn ý theo góp ý và giữ nguyên ý tưởng/tóm tắt', () async {
      final mockClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, Object?>;
        final contents = body['contents']! as List<Object?>;
        final first = contents.first! as Map<String, Object?>;
        final parts = first['parts']! as List<Object?>;
        final promptText = (parts.first! as Map<String, Object?>)['text']! as String;
        expect(promptText, contains('Cho nhân vật chính lạnh lùng hơn'));
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'text': '''
[TÊN TRUYỆN]
Kiếm Khí Trường Hà

[BỐI CẢNH]
Thế giới kiếm đạo 9 cảnh giới, tông môn phân tranh.

[NHÂN VẬT]
- Hứa Thanh: thiếu niên lạnh lùng, ít nói.

[DÀN Ý]
Hồi 1: Rời thôn. Hồi 2: Đại hội tông môn.
''',
                      },
                    ],
                  },
                },
              ],
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final svc = GeminiStoryService(client: mockClient);
      final refined = await svc.refineOutline(
        apiKey: 'TEST_KEY',
        model: 'gemini-flash-lite-latest',
        currentTitle: 'Kiếm Khí Trường Hà',
        currentBible: const StoryBible(
          idea: 'Ý tưởng gốc không đổi',
          setting: 'Cũ',
          characters: 'Hứa Thanh vui vẻ',
          outline: 'Dàn ý cũ',
          summary: 'Chương 1: Đã viết',
        ),
        style: 'Kiếm hiệp',
        feedback: 'Cho nhân vật chính lạnh lùng hơn và thêm đại hội tông môn',
      );
      expect(refined.bible.idea, contains('Ý tưởng gốc không đổi'));
      expect(
        refined.bible.idea,
        contains('- Góp ý: Cho nhân vật chính lạnh lùng hơn và thêm đại hội tông môn'),
      );
      expect(refined.bible.summary, 'Chương 1: Đã viết');
      expect(refined.bible.characters, contains('lạnh lùng'));
      expect(refined.bible.outline, contains('Đại hội tông môn'));
    });

    test('buildChapterPrompt đối chiếu đủ Ý tưởng, Bối cảnh, Nhân vật, Dàn ý, Tóm tắt', () {
      const bible = StoryBible(
        idea: 'Ý tưởng gốc W',
        setting: 'Bối cảnh X',
        characters: 'Nhân vật Y',
        outline: 'Dàn ý Z',
        summary: 'Chương 1: Mở đầu',
      );
      final prompt = GeminiStoryService.buildChapterPrompt(
        bookTitle: 'Bộ A',
        bible: bible,
        style: 'Tiên hiệp',
        recentChapters: const [],
        chapterNumber: 2,
        userDirection: 'Gặp kỳ ngộ',
        targetWords: 1500,
      );
      expect(prompt, contains('=== Ý TƯỞNG GỐC ==='));
      expect(prompt, contains('Ý tưởng gốc W'));
      expect(prompt, contains('=== BỐI CẢNH & THẾ GIỚI QUAN ==='));
      expect(prompt, contains('Bối cảnh X'));
      expect(prompt, contains('=== THIẾT LẬP NHÂN VẬT ==='));
      expect(prompt, contains('Nhân vật Y'));
      expect(prompt, contains('=== DÀN Ý CỐT TRUYỆN ==='));
      expect(prompt, contains('Dàn ý Z'));
      expect(prompt, contains('=== TÓM TẮT CÁC CHƯƠNG ĐÃ VIẾT ==='));
      expect(prompt, contains('Gặp kỳ ngộ'));
    });

    test('streamChapter parse SSE stream trả đủ nội dung', () async {
      final sseBody = [
        'data: ${jsonEncode({'candidates': [{'content': {'parts': [{'text': '# Chương 1: Khởi đầu\n\n'}]}}]})}',
        'data: ${jsonEncode({'candidates': [{'content': {'parts': [{'text': 'Trời mưa tầm tã.'}]}}]})}',
        'data: [DONE]',
      ].join('\n\n');

      final mockClient = MockClient.streaming((request, _) async {
        expect(request.headers['x-goog-api-key'], 'TEST_KEY');
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable([utf8.encode(sseBody)]),
          200,
        );
      });
      final svc = GeminiStoryService(client: mockClient);
      final chunks = await svc
          .streamChapter(
            apiKey: 'TEST_KEY',
            model: 'gemini-2.5-flash',
            bookTitle: 'Thử',
            bible: const StoryBible(setting: 'A'),
            style: 'Tiên hiệp',
            recentChapters: const [],
            chapterNumber: 1,
            userDirection: '',
            targetWords: 800,
          )
          .toList();
      final full = chunks.join();
      final extracted = GeminiStoryService.extractChapterTitleAndContent(
        full,
        1,
      );
      expect(extracted.title, 'Chương 1: Khởi đầu');
      expect(extracted.content, contains('Trời mưa tầm tã.'));
    });

    test('lỗi 429 và thiếu API key trả GeminiException tiếng Việt', () async {
      final svc429 = GeminiStoryService(
        client: MockClient((_) async => http.Response('rate limit', 429)),
      );
      await expectLater(
        svc429.testConnection(apiKey: '', model: 'gemini-2.5-flash'),
        throwsA(isA<GeminiException>()),
      );
      await expectLater(
        svc429.testConnection(apiKey: 'K', model: 'gemini-2.5-flash'),
        throwsA(
          isA<GeminiException>().having(
            (e) => e.message,
            'message',
            contains('429'),
          ),
        ),
      );
    });
  });
}
