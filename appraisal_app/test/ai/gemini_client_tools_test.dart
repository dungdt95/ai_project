import 'dart:convert';

import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

FakeReply withGrounding(Object? chunks, {String text = 'Xin chào'}) =>
    FakeReply(
      200,
      jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': text},
              ],
            },
            'groundingMetadata': {'groundingChunks': chunks},
          },
        ],
      }),
    );

void main() {
  Future<AiTextResult> run(
    FakeAdapter a, {
    List<Map<String, Object?>> tools = const [],
  }) => fakeGeminiClient(a).generateTextResult(
    apiKey: 'K',
    model: 'gemini-test',
    prompt: 'p',
    tools: tools,
  );

  test(
    'tools được gửi nguyên trong body; không tools thì không có khoá tools',
    () async {
      final a = FakeAdapter([FakeReply.text('a'), FakeReply.text('b')]);
      await run(a, tools: const [googleSearchTool]);
      await run(a);
      expect((a.bodies[0]! as Map)['tools'], [
        {'google_search': <String, Object?>{}},
      ]);
      expect((a.bodies[1]! as Map).containsKey('tools'), isFalse);
    },
  );

  test('đọc nguồn từ groundingMetadata.groundingChunks[].web, bỏ trùng/sai kiểu/scheme lạ', () async {
    final a = FakeAdapter([
      withGrounding([
        {
          'web': {'uri': 'https://a.vn/x', 'title': 'A'},
        },
        {
          'web': {'uri': 'https://a.vn/x', 'title': 'trùng'},
        },
        {
          'web': {'uri': 'ftp://b.vn', 'title': 'ftp'},
        },
        {
          'web': {'uri': 'https://c.vn', 'title': '  '},
        },
        {
          'web': {'uri': 5},
        },
        {
          'retrievedContext': {'uri': 'https://d.vn'},
        },
        'rác',
        {
          'web': {'uri': 'https:///khong-host'},
        },
      ]),
    ]);
    final r = await run(a, tools: const [googleSearchTool]);
    expect(r.sources.map((s) => s.uri), ['https://a.vn/x', 'https://c.vn']);
    expect(r.sources[0].title, 'A');
    expect(r.sources[1].title, 'c.vn'); // tiêu đề rỗng → tên miền
  });

  test(
    'groundingChunks sai kiểu hoặc không có → không có nguồn, không lỗi',
    () async {
      for (final chunks in <Object?>['x', 5, null, <Object?>[]]) {
        final r = await run(FakeAdapter([withGrounding(chunks)]));
        expect(r.sources, isEmpty);
        expect(r.text, 'Xin chào');
      }
      expect((await run(FakeAdapter([FakeReply.text('t')]))).sources, isEmpty);
    },
  );

  test('generateText vẫn trả text đã cắt khoảng trắng', () async {
    final a = FakeAdapter([FakeReply.text('  Thêm  ')]);
    final t = await fakeGeminiClient(a)
        .generateText(apiKey: 'K', model: 'gemini-test', prompt: 'p');
    expect(t, 'Thêm');
  });

  test(
    '429 mang statusCode để dịch vụ ước giá nhận biết dự phòng; 400 cũng vậy',
    () async {
      for (final code in [429, 400]) {
        await expectLater(
          run(FakeAdapter([FakeReply(code, '{}')])),
          throwsA(
            isA<AiException>().having((e) => e.statusCode, 'statusCode', code),
          ),
        );
      }
    },
  );

  test(
    'truyền cancelToken: huỷ trước khi gọi → AiCancelledException',
    () async {
      // CancelToken từ dio; huỷ sẵn nên request bị huỷ ngay.
      final a = FakeAdapter([FakeReply.text('x')]);
      final token = CancelToken()..cancel();
      await expectLater(
        fakeGeminiClient(a).generateTextResult(
          apiKey: 'K',
          model: 'gemini-test',
          prompt: 'p',
          cancelToken: token,
        ),
        throwsA(isA<AiCancelledException>()),
      );
    },
  );
}
