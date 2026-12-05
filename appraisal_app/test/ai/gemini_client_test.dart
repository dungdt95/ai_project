import 'dart:typed_data';
import 'dart:convert';

import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

const _schema = {'type': 'OBJECT'};

Future<Object?> _call(GeminiClient c, {String key = 'SECRET-KEY-123'}) =>
    c.generateStructured<Object?>(
      apiKey: key,
      model: 'gemini-test',
      prompt: 'xin chào',
      schema: _schema,
      parse: (json) {
        if (json is! Map || json['ok'] != true) {
          throw const FormatException('sai');
        }
        return json;
      },
    );

void main() {
  group('key & request', () {
    test('key nằm ở header x-goog-api-key, URL không chứa key', () async {
      final adapter = FakeAdapter([FakeReply.text('{"ok":true}')]);
      final result = await _call(fakeGeminiClient(adapter));
      expect(result, {'ok': true});
      final req = adapter.requests.single;
      expect(req.headers['x-goog-api-key'], 'SECRET-KEY-123');
      expect(req.uri.toString(), isNot(contains('SECRET-KEY-123')));
      expect(req.queryParameters.containsKey('key'), isFalse);
      expect(req.uri.path, '/v1beta/models/gemini-test:generateContent');
      final body = adapter.bodies.single as Map;
      expect(
        (body['generationConfig'] as Map)['responseMimeType'],
        'application/json',
      );
      expect((body['generationConfig'] as Map)['responseSchema'], _schema);
    });

    test('timeout kết nối 20s, nhận 90s', () {
      final dio = GeminiClient.createDio();
      expect(dio.options.connectTimeout, const Duration(seconds: 20));
      expect(dio.options.receiveTimeout, const Duration(seconds: 180));
    });

    test('ảnh gửi dạng inline_data base64', () async {
      final adapter = FakeAdapter([FakeReply.text('{"ok":true}')]);
      await fakeGeminiClient(adapter).generateStructured<Object?>(
        apiKey: 'k',
        model: 'm',
        prompt: 'p',
        schema: _schema,
        images: [
          AiImage(Uint8List.fromList([1, 2, 3])),
        ],
        parse: (j) => j,
      );
      final parts =
          (((adapter.bodies.single as Map)['contents'] as List).first
                  as Map)['parts']
              as List;
      final inline = (parts[1] as Map)['inline_data'] as Map;
      expect(inline['mime_type'], 'image/jpeg');
      expect(inline['data'], base64Encode([1, 2, 3]));
    });

    test('không có key -> MissingApiKeyException, không gọi mạng', () async {
      final adapter = FakeAdapter([FakeReply.text('{}')]);
      await expectLater(
        _call(fakeGeminiClient(adapter), key: '  '),
        throwsA(isA<MissingApiKeyException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('generateText không gửi responseSchema', () async {
      final adapter = FakeAdapter([FakeReply.text('  Thêm đường  ')]);
      final text = await fakeGeminiClient(adapter)
          .generateText(apiKey: 'k', model: 'm', prompt: 'p');
      expect(text, 'Thêm đường');
      final cfg = (adapter.bodies.single as Map)['generationConfig'] as Map;
      expect(cfg.containsKey('responseSchema'), isFalse);
    });
  });

  group('map lỗi tiếng Việt', () {
    Future<String> messageFor(FakeReply reply) async {
      try {
        await _call(fakeGeminiClient(FakeAdapter([reply])));
      } on AiException catch (e) {
        return e.message;
      }
      fail('không ném AiException');
    }

    test('401/403/400 -> key không hợp lệ', () async {
      for (final code in [400, 401, 403]) {
        expect(
          await messageFor(FakeReply(code, '{}')),
          contains('API Key không hợp lệ'),
        );
      }
    });
    test('404 -> model không tồn tại', () async {
      expect(
        await messageFor(const FakeReply(404, '{}')),
        contains('Model AI'),
      );
    });
    test('429 -> hết hạn mức', () async {
      expect(await messageFor(const FakeReply(429, '{}')), contains('hạn mức'));
    });
    test('5xx -> máy chủ bận', () async {
      expect(
        await messageFor(const FakeReply(503, '{}')),
        contains('Máy chủ Gemini đang bận'),
      );
    });
    test('lỗi mạng -> không có kết nối', () async {
      expect(
        await messageFor(const FakeReply.network()),
        contains('Không có kết nối mạng'),
      );
    });
    test('thông điệp lỗi không chứa key', () async {
      final msg = await messageFor(const FakeReply(401, '{}'));
      expect(msg, isNot(contains('SECRET-KEY-123')));
    });
    test('prompt bị chặn -> AiException, không retry', () async {
      final adapter = FakeAdapter([
        FakeReply(
          200,
          jsonEncode({
            'promptFeedback': {'blockReason': 'SAFETY'},
          }),
        ),
      ]);
      await expectLater(
        _call(fakeGeminiClient(adapter)),
        throwsA(isA<AiException>()),
      );
      expect(adapter.requests, hasLength(1));
    });
  });

  group('JSON hỏng -> retry đúng 1 lần', () {
    test('lần 1 hỏng, lần 2 đúng -> thành công (2 request)', () async {
      final adapter = FakeAdapter([
        FakeReply.text('không phải json {'),
        FakeReply.text('```json\n{"ok":true}\n```'),
      ]);
      final result = await _call(fakeGeminiClient(adapter));
      expect(result, {'ok': true});
      expect(adapter.requests, hasLength(2));
    });

    test('hỏng cả hai lần -> báo lỗi, đúng 2 request', () async {
      final adapter = FakeAdapter([FakeReply.text('xxx')]);
      await expectLater(
        _call(fakeGeminiClient(adapter)),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'message',
            contains('chưa đúng định dạng'),
          ),
        ),
      );
      expect(adapter.requests, hasLength(2));
    });

    test('JSON đúng cú pháp nhưng parse từ chối -> cũng retry', () async {
      final adapter = FakeAdapter([FakeReply.text('{"ok":false}')]);
      await expectLater(
        _call(fakeGeminiClient(adapter)),
        throwsA(isA<AiException>()),
      );
      expect(adapter.requests, hasLength(2));
    });

    test('lỗi mạng không bị retry kiểu JSON', () async {
      final adapter = FakeAdapter([const FakeReply.network()]);
      await expectLater(
        _call(fakeGeminiClient(adapter)),
        throwsA(isA<AiException>()),
      );
      expect(adapter.requests, hasLength(1));
    });
  });

  group('listModels', () {
    test('lọc generateContent, bỏ tiền tố models/, key ở header', () async {
      final adapter = FakeAdapter([
        FakeReply(
          200,
          jsonEncode({
            'models': [
              {
                'name': 'models/gemini-a',
                'supportedGenerationMethods': ['generateContent'],
              },
              {
                'name': 'models/embedding-x',
                'supportedGenerationMethods': ['embedContent'],
              },
              {
                'name': 'models/gemini-b',
                'supportedGenerationMethods': ['generateContent'],
              },
            ],
          }),
        ),
      ]);
      final models = await fakeGeminiClient(adapter).listModels(apiKey: 'K1');
      expect(models, ['gemini-a', 'gemini-b']);
      expect(adapter.requests.single.headers['x-goog-api-key'], 'K1');
      expect(adapter.requests.single.uri.toString(), isNot(contains('K1')));
    });

    test('key sai -> thông báo tiếng Việt', () async {
      await expectLater(
        fakeGeminiClient(FakeAdapter([const FakeReply(403, '{}')]))
            .listModels(apiKey: 'bad'),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'message',
            contains('không hợp lệ'),
          ),
        ),
      );
    });
  });
}
