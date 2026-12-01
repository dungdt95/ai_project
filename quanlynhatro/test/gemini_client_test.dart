import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quanlynhatro/services/ai/gemini_client.dart';
import 'package:quanlynhatro/services/ai/meter_ocr_service.dart';

http.Response okText(String text) => http.Response.bytes(
    utf8.encode(jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': text}
            ]
          }
        }
      ]
    })),
    200);

http.Response okJson(Map<String, dynamic> j) => okText(jsonEncode(j));

String modelOf(http.Request r) =>
    RegExp(r'models/([^:]+):generateContent').firstMatch(r.url.path)!.group(1)!;

Future<GeminiJsonResult> call(GeminiClient c, List<String> models) =>
    c.generateJsonFromImage(
      apiKey: 'KEY-GIA',
      models: models,
      imageBytes: Uint8List.fromList([1, 2, 3]),
      prompt: 'p',
      responseSchema: meterResponseSchema,
    );

GeminiClient clientWith(MockClient mc, {Duration? timeout}) => GeminiClient(
      client: mc,
      delay: (_) async {},
      timeout: timeout ?? const Duration(seconds: 30),
    );

void main() {
  test('thành công ngay ở model đầu', () async {
    final seen = <String>[];
    final mc = MockClient((req) async {
      seen.add(modelOf(req));
      expect(req.headers['x-goog-api-key'], 'KEY-GIA');
      expect(req.url.toString().contains('KEY-GIA'), isFalse); // key không ở URL
      final body = jsonDecode(req.body) as Map;
      expect(body['generationConfig']['responseMimeType'], 'application/json');
      expect(body['generationConfig']['temperature'], 0);
      return okJson({'reading': 5735, 'digits': '05735', 'confidence': 'high'});
    });
    final r = await call(clientWith(mc), ['m1', 'm2']);
    expect(r.model, 'm1');
    expect(r.json['reading'], 5735);
    expect(seen, ['m1']);
  });

  test('503 hai lần rồi chuyển sang model kế', () async {
    final seen = <String>[];
    final mc = MockClient((req) async {
      final m = modelOf(req);
      seen.add(m);
      if (m == 'm1') return http.Response('{}', 503);
      return okJson({'reading': 1, 'digits': '00001', 'confidence': 'high'});
    });
    final r = await call(clientWith(mc), ['m1', 'm2']);
    expect(r.model, 'm2');
    expect(seen, ['m1', 'm1', 'm2']); // tối đa 2 lần/model
  });

  test('429 chuyển model ngay, không thử lại', () async {
    final seen = <String>[];
    final mc = MockClient((req) async {
      final m = modelOf(req);
      seen.add(m);
      if (m == 'm1') return http.Response('{}', 429);
      return okJson({'reading': 1, 'digits': '1', 'confidence': 'low'});
    });
    final r = await call(clientWith(mc), ['m1', 'm2']);
    expect(r.model, 'm2');
    expect(seen, ['m1', 'm2']);
  });

  test('403 dừng ngay với thông báo tiếng Việt, không thử model khác', () async {
    var calls = 0;
    final mc = MockClient((req) async {
      calls++;
      return http.Response('{"error":{"message":"API key not valid"}}', 403);
    });
    try {
      await call(clientWith(mc), ['m1', 'm2']);
      fail('phải ném lỗi');
    } on GeminiException catch (e) {
      expect(e.kind, GeminiErrorKind.invalidKey);
      expect(e.message, contains('API key'));
      expect(e.message, isNot(contains('KEY-GIA')));
    }
    expect(calls, 1);
  });

  test('400 cũng là lỗi key/yêu cầu: dừng ngay', () async {
    final mc = MockClient((req) async => http.Response('{}', 400));
    expect(
        () => call(clientWith(mc), ['m1', 'm2']),
        throwsA(isA<GeminiException>()
            .having((e) => e.kind, 'kind', GeminiErrorKind.invalidKey)));
  });

  test('tất cả model lỗi (503, mạng, timeout) -> lỗi tạm thời', () async {
    var n = 0;
    final mc = MockClient((req) async {
      n++;
      switch (modelOf(req)) {
        case 'm1':
          return http.Response('{}', 503);
        case 'm2':
          throw const SocketException('mất mạng');
        default:
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return http.Response('{}', 200);
      }
    });
    final c = clientWith(mc, timeout: const Duration(milliseconds: 20));
    try {
      await call(c, ['m1', 'm2', 'm3']);
      fail('phải ném lỗi');
    } on GeminiException catch (e) {
      expect(e.kind, GeminiErrorKind.temporary);
      expect(e.isTemporary, isTrue);
      expect(e.message, contains('quét lại sau'));
    }
    expect(n, 6); // 3 model x 2 lần
  });

  test('timeout rồi model kế thành công', () async {
    final mc = MockClient((req) async {
      if (modelOf(req) == 'slow') {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return http.Response('{}', 200);
      }
      return okJson({'reading': 7, 'digits': '7', 'confidence': 'high'});
    });
    final c = clientWith(mc, timeout: const Duration(milliseconds: 20));
    final r = await call(c, ['slow', 'fast']);
    expect(r.model, 'fast');
  });

  test('JSON trả về hỏng -> sang model kế', () async {
    final mc = MockClient((req) async {
      if (modelOf(req) == 'm1') return okText('không phải json');
      return okJson({'reading': 9, 'digits': '9', 'confidence': 'high'});
    });
    expect((await call(clientWith(mc), ['m1', 'm2'])).model, 'm2');
  });

  test('thiếu key hoặc model -> notConfigured, không gọi mạng', () async {
    var calls = 0;
    final mc = MockClient((req) async {
      calls++;
      return http.Response('{}', 200);
    });
    final c = clientWith(mc);
    expect(
        () => c.generateText(apiKey: ' ', models: ['m'], prompt: 'x'),
        throwsA(isA<GeminiException>()
            .having((e) => e.kind, 'kind', GeminiErrorKind.notConfigured)));
    expect(
        () => c.generateText(apiKey: 'k', models: [' '], prompt: 'x'),
        throwsA(isA<GeminiException>()
            .having((e) => e.kind, 'kind', GeminiErrorKind.notConfigured)));
    expect(calls, 0);
  });

  test('hết ngân sách thời gian -> lỗi tạm thời', () async {
    final mc = MockClient((req) async => http.Response('{}', 503));
    final c = GeminiClient(
        client: mc, delay: (_) async {}, totalBudget: Duration.zero);
    expect(
        () => call(c, ['m1']),
        throwsA(isA<GeminiException>()
            .having((e) => e.isTemporary, 'isTemporary', isTrue)));
  });
}
