import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quanlychitieu/services/ai/ai_client.dart';
import 'package:quanlychitieu/services/ai/gemini_client.dart';

const _fakeKey = 'FAKE-KEY-123';
const _schema = {'type': 'OBJECT'};

GeminiClient _client(MockClientHandler handler, {Duration? timeout}) => GeminiClient(
      apiKey: _fakeKey,
      httpClient: MockClient(handler),
      timeout: timeout ?? const Duration(seconds: 5),
    );

http.Response _ok(Object parts) => http.Response(
      jsonEncode({
        'candidates': [
          {
            'content': {'parts': parts},
          },
        ],
      }),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Future<AiErrorCode> _codeOf(Future<Object?> f) async {
  try {
    await f;
  } on AiException catch (e) {
    expect(e.message, isNotEmpty);
    return e.code;
  }
  fail('Không ném AiException');
}

void main() {
  group('map lỗi HTTP', () {
    Future<AiErrorCode> codeFor(int status, [String body = '{}']) => _codeOf(
        _client((_) async => http.Response(body, status)).generateJson('x', _schema));

    test('403 và 401 → invalidKey', () async {
      expect(await codeFor(403), AiErrorCode.invalidKey);
      expect(await codeFor(401), AiErrorCode.invalidKey);
    });

    test('400 API key not valid → invalidKey; 400 khác → badResponse', () async {
      expect(await codeFor(400, '{"error":{"message":"API key not valid. Please pass a valid API key."}}'),
          AiErrorCode.invalidKey);
      expect(await codeFor(400, '{"error":{"message":"Invalid JSON payload"}}'), AiErrorCode.badResponse);
    });

    test('429 → quota, 500 → badResponse', () async {
      expect(await codeFor(429), AiErrorCode.quota);
      expect(await codeFor(503), AiErrorCode.badResponse);
    });

    test('SocketException và ClientException → network', () async {
      expect(
          await _codeOf(_client((_) async => throw const SocketException('x')).generateJson('x', _schema)),
          AiErrorCode.network);
      expect(
          await _codeOf(_client((_) async => throw http.ClientException('x')).generateJson('x', _schema)),
          AiErrorCode.network);
    });

    test('quá thời gian → timeout', () async {
      final c = _client((_) => Completer<http.Response>().future,
          timeout: const Duration(milliseconds: 20));
      expect(await _codeOf(c.generateJson('x', _schema)), AiErrorCode.timeout);
    });

    test('200 nhưng không có candidates / JSON hỏng → badResponse', () async {
      expect(await codeFor(200, '{}'), AiErrorCode.badResponse);
      expect(await codeFor(200, 'not json'), AiErrorCode.badResponse);
    });
  });

  group('generateJson', () {
    test('khóa nằm trong header, không có trong URL; ảnh gửi dạng inlineData', () async {
      late http.Request seen;
      final c = _client((req) async {
        seen = req;
        return _ok([
          {'text': '{"total": 1}'},
        ]);
      });
      final r = await c.generateJson('p', _schema, imageBytes: Uint8List.fromList([1, 2, 3]), mimeType: 'image/png');
      expect(r['total'], 1);
      expect(seen.headers['x-goog-api-key'], _fakeKey);
      expect(seen.url.toString().contains(_fakeKey), isFalse);
      expect(seen.url.path, '/v1beta/models/$kDefaultGeminiModel:generateContent');
      final body = jsonDecode(seen.body) as Map;
      expect(body['generationConfig']['responseMimeType'], 'application/json');
      final part = body['contents'][0]['parts'][1]['inlineData'];
      expect(part['mimeType'], 'image/png');
      expect(part['data'], base64Encode([1, 2, 3]));
    });

    test('chấp nhận JSON bọc trong code fence; JSON lỗi → badResponse', () async {
      final fenced = _client((_) async => _ok([
            {'text': '```json\n{"a": 2}\n```'},
          ]));
      expect((await fenced.generateJson('p', _schema))['a'], 2);
      final broken = _client((_) async => _ok([
            {'text': '{"a": '},
          ]));
      expect(await _codeOf(broken.generateJson('p', _schema)), AiErrorCode.badResponse);
      final notObject = _client((_) async => _ok([
            {'text': '[1,2]'},
          ]));
      expect(await _codeOf(notObject.generateJson('p', _schema)), AiErrorCode.badResponse);
    });

    test('tên model chứa ký tự lạ bị từ chối, không gửi request', () async {
      var called = false;
      final c = GeminiClient(
        apiKey: _fakeKey,
        model: 'a/../b?x=1',
        httpClient: MockClient((_) async {
          called = true;
          return _ok([]);
        }),
      );
      expect(await _codeOf(c.generateJson('p', _schema)), AiErrorCode.badResponse);
      expect(called, isFalse);
    });
  });

  group('chat / function calling', () {
    test('đọc functionCall và giữ nguyên raw để gửi lại', () async {
      final calls = <Map>[];
      final c = _client((req) async {
        calls.add(jsonDecode(req.body) as Map);
        if (calls.length == 1) {
          return _ok([
            {
              'functionCall': {
                'name': 'getSummary',
                'args': {'start': '2026-12-01', 'end': '2026-12-31'},
              },
              'thoughtSignature': 'sig',
            },
          ]);
        }
        return _ok([
          {'text': 'Xong'},
        ]);
      });
      final r1 = await c.chat(
        [const AiMessage.user('hi')],
        systemInstruction: 'sys',
        tools: const [AiToolDeclaration('getSummary', 'd', {'type': 'OBJECT'})],
      );
      expect(r1.calls.single.name, 'getSummary');
      expect(r1.calls.single.args['start'], '2026-12-01');
      expect(calls[0]['tools'][0]['functionDeclarations'][0]['name'], 'getSummary');
      expect(calls[0]['systemInstruction']['parts'][0]['text'], 'sys');

      final r2 = await c.chat([
        const AiMessage.user('hi'),
        AiMessage.model(calls: r1.calls, raw: r1.raw),
        const AiMessage.tool([AiToolResult('getSummary', {'income': 1})]),
      ]);
      expect(r2.text, 'Xong');
      final sent = calls[1]['contents'] as List;
      expect(sent[1]['parts'][0]['thoughtSignature'], 'sig');
      expect(sent[2]['parts'][0]['functionResponse']['name'], 'getSummary');
    });
  });
}
