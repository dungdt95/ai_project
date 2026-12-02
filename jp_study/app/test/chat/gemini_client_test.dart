import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jpstudy/data/chat/api_key_store.dart';
import 'package:jpstudy/data/chat/chat_llm_client.dart';
import 'package:jpstudy/data/chat/chat_models.dart';
import 'package:jpstudy/data/chat/gemini_client.dart';
import 'package:jpstudy/data/chat/gemini_events.dart';

/// Key GIẢ chỉ dùng trong test (không phải key thật).
const _key = 'test-only-fake-gemini-key-0000-wxyz';

String sse(List<Map<String, Object?>> events) => [for (final e in events) 'data: ${jsonEncode(e)}\n\n'].join();

Map<String, Object?> textChunk(String t, {String? finish}) => {
  'candidates': [
    {
      'content': {
        'role': 'model',
        'parts': [
          {'text': t},
        ],
      },
      'finishReason': ?finish,
    },
  ],
  'usageMetadata': {'promptTokenCount': 3},
};

ChatRequest req({String model = 'gemini-3.8-flash'}) => ChatRequest(
  model: model,
  systemPrompt: 'SYS',
  turns: const [
    ChatTurn(isUser: true, text: 'Xin chào'),
    ChatTurn(isUser: false, text: 'Chào bạn'),
  ],
  maxOutputTokens: 256,
);

http.StreamedResponse ok(Stream<List<int>> s) =>
    http.StreamedResponse(s, 200, headers: {'content-type': 'text/event-stream'});

Future<List<ChatDelta>> run(GeminiClient c, [ChatRequest? r]) => c.stream(r ?? req()).toList();

String errBody(int code, String status, [String msg = 'm']) => jsonEncode({
  'error': {'code': code, 'message': msg, 'status': status},
});

void main() {
  group('parseGeminiPayload', () {
    test('text + finishReason trong cùng chunk', () {
      final d = parseGeminiPayload(jsonEncode(textChunk('こんにちは', finish: 'STOP')));
      expect(d, hasLength(2));
      expect((d[0] as ChatText).text, 'こんにちは');
      expect((d[1] as ChatFinish).reason, 'STOP');
    });

    test('nhiều parts được nối, part thought bị bỏ', () {
      final json = {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'suy nghĩ', 'thought': true},
                {'text': 'A'},
                {'text': 'B'},
              ],
            },
          },
        ],
      };
      expect((parseGeminiPayload(jsonEncode(json)).single as ChatText).text, 'AB');
    });

    test('MAX_TOKENS là kết thúc; SAFETY là bị chặn', () {
      expect(parseGeminiPayload(jsonEncode(textChunk('', finish: 'MAX_TOKENS'))).single, isA<ChatFinish>());
      final blocked = parseGeminiPayload(jsonEncode(textChunk('', finish: 'SAFETY'))).single as ChatBlocked;
      expect(blocked.reason, 'SAFETY');
    });

    test('promptFeedback.blockReason (không có candidates)', () {
      final d = parseGeminiPayload(
        jsonEncode({
          'promptFeedback': {'blockReason': 'PROHIBITED_CONTENT'},
        }),
      );
      expect((d.single as ChatBlocked).reason, 'PROHIBITED_CONTENT');
    });

    test('chunk chỉ có usageMetadata thì không phát gì', () {
      final json = jsonEncode({
        'usageMetadata': {'totalTokenCount': 9},
      });
      expect(parseGeminiPayload(json), isEmpty);
    });

    test('JSON hỏng / không phải object / sai cấu trúc → lỗi badResponse', () {
      for (final bad in ['{"candidates":', 'null', '[1,2]', '"x"', '{}']) {
        final d = parseGeminiPayload(bad).single as ChatError;
        expect(d.code, ChatErrorCode.badResponse, reason: bad);
      }
    });

    test('lỗi nằm trong thân stream', () {
      final d = parseGeminiPayload(errBody(429, 'RESOURCE_EXHAUSTED', 'quota'));
      expect((d.single as ChatError).code, ChatErrorCode.rateLimited);
    });
  });

  group('errorFromGeminiBody', () {
    test('bảng ánh xạ mã HTTP', () {
      expect(
        errorFromGeminiBody(
          400,
          errBody(400, 'INVALID_ARGUMENT', 'API key not valid. Please pass a valid API key.'),
        ).code,
        ChatErrorCode.invalidKey,
      );
      expect(errorFromGeminiBody(400, errBody(400, 'INVALID_ARGUMENT')).code, ChatErrorCode.badRequest);
      expect(errorFromGeminiBody(401, errBody(401, 'UNAUTHENTICATED')).code, ChatErrorCode.invalidKey);
      expect(errorFromGeminiBody(403, errBody(403, 'PERMISSION_DENIED')).code, ChatErrorCode.invalidKey);
      expect(errorFromGeminiBody(404, errBody(404, 'NOT_FOUND')).code, ChatErrorCode.modelNotFound);
      expect(errorFromGeminiBody(429, errBody(429, 'RESOURCE_EXHAUSTED')).code, ChatErrorCode.rateLimited);
      expect(errorFromGeminiBody(500, errBody(500, 'INTERNAL')).code, ChatErrorCode.server);
      expect(errorFromGeminiBody(503, errBody(503, 'UNAVAILABLE')).code, ChatErrorCode.server);
      expect(errorFromGeminiBody(418, 'x').code, ChatErrorCode.other);
    });

    test('API_KEY_INVALID nằm trong details cũng nhận ra; thân hỏng/rỗng vẫn có mã theo HTTP', () {
      final withDetails = jsonEncode({
        'error': {
          'code': 400,
          'status': 'INVALID_ARGUMENT',
          'details': [
            {'reason': 'API_KEY_INVALID'},
          ],
        },
      });
      expect(errorFromGeminiBody(400, withDetails).code, ChatErrorCode.invalidKey);
      expect(errorFromGeminiBody(404, '<html>oops').code, ChatErrorCode.modelNotFound);
      expect(errorFromGeminiBody(500, '').code, ChatErrorCode.server);
    });
  });

  group('GeminiClient', () {
    late MemoryApiKeyStore keys;
    setUp(() => keys = MemoryApiKeyStore(_key));

    test('URL đúng, key CHỈ ở header x-goog-api-key (không ở URL/body), thân đúng định dạng', () async {
      late http.BaseRequest seen;
      late String seenBody;
      final mock = MockClient.streaming((r, body) async {
        seen = r;
        seenBody = utf8.decode(await body.expand((x) => x).toList());
        return ok(Stream.value(utf8.encode(sse([textChunk('Hi', finish: 'STOP')]))));
      });
      final out = await run(GeminiClient(client: mock, keyStore: keys));

      expect(seen.method, 'POST');
      expect(
        seen.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:streamGenerateContent?alt=sse',
      );
      expect(seen.headers['x-goog-api-key'], _key);
      expect(seen.headers['Content-Type'] ?? seen.headers['content-type'], contains('application/json'));
      expect(seen.url.toString(), isNot(contains(_key)));
      expect(seen.url.queryParameters.keys, ['alt']);
      expect(seenBody, isNot(contains(_key)), reason: 'key không được nằm trong thân yêu cầu');

      final json = jsonDecode(seenBody) as Map<String, Object?>;
      expect(json['systemInstruction'], {
        'parts': [
          {'text': 'SYS'},
        ],
      });
      expect(json['contents'], [
        {
          'role': 'user',
          'parts': [
            {'text': 'Xin chào'},
          ],
        },
        {
          'role': 'model',
          'parts': [
            {'text': 'Chào bạn'},
          ],
        },
      ]);
      expect(json['generationConfig'], {'maxOutputTokens': 256});
      expect(out.whereType<ChatText>().single.text, 'Hi');
      expect(out.last, isA<ChatFinish>());
    });

    test('stream nhiều chunk, dữ liệu cắt tuỳ ý giữa các gói byte (kể cả giữa ký tự đa byte)', () async {
      final bytes = utf8.encode(sse([textChunk('日本'), textChunk('語です'), textChunk('', finish: 'STOP')]));
      final mock = MockClient.streaming((r, body) async {
        final parts = [for (var i = 0; i < bytes.length; i += 7) bytes.sublist(i, (i + 7).clamp(0, bytes.length))];
        return ok(Stream.fromIterable(parts));
      });
      final out = await run(GeminiClient(client: mock, keyStore: keys));
      expect(out.whereType<ChatText>().map((e) => e.text).join(), '日本語です');
      expect(out.last, isA<ChatFinish>());
    });

    test('chưa có key → noKey và KHÔNG gửi request nào', () async {
      var called = false;
      final mock = MockClient.streaming((r, b) async {
        called = true;
        return ok(const Stream.empty());
      });
      final out = await run(GeminiClient(client: mock, keyStore: MemoryApiKeyStore()));
      expect((out.single as ChatError).code, ChatErrorCode.noKey);
      expect(called, isFalse);
    });

    test('model có ký tự lạ bị từ chối trước khi gửi (không chèn được vào đường dẫn)', () async {
      var called = false;
      final mock = MockClient.streaming((r, b) async {
        called = true;
        return ok(const Stream.empty());
      });
      final out = await run(GeminiClient(client: mock, keyStore: keys), req(model: 'x/../y?key=1'));
      expect((out.single as ChatError).code, ChatErrorCode.modelNotFound);
      expect(called, isFalse);
    });

    for (final c in [
      (400, 'INVALID_ARGUMENT', 'API key not valid', ChatErrorCode.invalidKey),
      (403, 'PERMISSION_DENIED', 'x', ChatErrorCode.invalidKey),
      (404, 'NOT_FOUND', 'x', ChatErrorCode.modelNotFound),
      (429, 'RESOURCE_EXHAUSTED', 'x', ChatErrorCode.rateLimited),
      (503, 'UNAVAILABLE', 'x', ChatErrorCode.server),
    ]) {
      test('HTTP ${c.$1} → ${c.$4}', () async {
        final mock = MockClient.streaming(
          (r, b) async => http.StreamedResponse(Stream.value(utf8.encode(errBody(c.$1, c.$2, c.$3))), c.$1),
        );
        // fallbackModel: null → kiểm riêng việc ánh xạ mã lỗi (tự chuyển model có test riêng bên dưới).
        final out = await run(GeminiClient(client: mock, keyStore: keys, fallbackModel: null));
        final e = out.single as ChatError;
        expect(e.code, c.$4);
        expect(e.httpStatus, c.$1);
      });
    }

    group('503 quá tải → tự chuyển model dự phòng', () {
      test('model chính 503 → báo ChatFallback rồi trả lời bằng gemini-3.5-flash-lite', () async {
        final urls = <String>[];
        final mock = MockClient.streaming((r, b) async {
          urls.add(r.url.toString());
          if (r.url.path.contains('gemini-3.8-flash')) {
            return http.StreamedResponse(Stream.value(utf8.encode(errBody(503, 'UNAVAILABLE', 'high demand'))), 503);
          }
          return ok(Stream.value(utf8.encode(sse([textChunk('OK.', finish: 'STOP')]))));
        });
        final out = await run(GeminiClient(client: mock, keyStore: keys));
        expect((out[0] as ChatFallback).model, 'gemini-3.5-flash-lite');
        expect((out[1] as ChatText).text, 'OK.');
        expect(out[2], isA<ChatFinish>());
        expect(urls.length, 2);
        expect(urls[1], contains('gemini-3.5-flash-lite:streamGenerateContent'));
        expect(urls.every((u) => !u.contains(_key)), isTrue);
      });

      test('model dự phòng cũng 503 → trả lỗi server, chỉ thử lại 1 lần', () async {
        var calls = 0;
        final mock = MockClient.streaming((r, b) async {
          calls++;
          return http.StreamedResponse(Stream.value(utf8.encode(errBody(503, 'UNAVAILABLE', 'x'))), 503);
        });
        final out = await run(GeminiClient(client: mock, keyStore: keys));
        expect(out.first, isA<ChatFallback>());
        expect((out.last as ChatError).code, ChatErrorCode.server);
        expect(calls, 2);
      });

      test('đang dùng chính model dự phòng → không chuyển; lỗi khác 503 → không chuyển', () async {
        final m503 = MockClient.streaming(
          (r, b) async => http.StreamedResponse(Stream.value(utf8.encode(errBody(503, 'UNAVAILABLE', 'x'))), 503),
        );
        final lite = await run(GeminiClient(client: m503, keyStore: keys), req(model: 'gemini-3.5-flash-lite'));
        expect(lite.single, isA<ChatError>());
        final m429 = MockClient.streaming(
          (r, b) async =>
              http.StreamedResponse(Stream.value(utf8.encode(errBody(429, 'RESOURCE_EXHAUSTED', 'x'))), 429),
        );
        expect((await run(GeminiClient(client: m429, keyStore: keys))).single, isA<ChatError>());
      });
    });

    test('lỗi kết nối (ClientException) → network', () async {
      final mock = MockClient.streaming((r, b) async => throw http.ClientException('Failed host lookup'));
      final out = await run(GeminiClient(client: mock, keyStore: keys));
      expect((out.single as ChatError).code, ChatErrorCode.network);
    });

    test('chờ kết nối quá hạn → timeout', () async {
      final mock = MockClient.streaming((r, b) => Completer<http.StreamedResponse>().future);
      final c = GeminiClient(
        client: mock,
        keyStore: keys,
        timeout: const Duration(milliseconds: 30),
        fallbackModel: null,
      );
      expect(((await run(c)).single as ChatError).code, ChatErrorCode.timeout);
    });

    test('model chính im lặng quá hạn byte đầu → tự chuyển model dự phòng', () async {
      final mock = MockClient.streaming((r, b) async {
        if (r.url.path.contains('gemini-3.8-flash')) return ok(StreamController<List<int>>().stream); // im lặng
        return ok(Stream.value(utf8.encode(sse([textChunk('OK.', finish: 'STOP')]))));
      });
      final c = GeminiClient(
        client: mock,
        keyStore: keys,
        timeout: const Duration(milliseconds: 30),
        firstByteTimeout: const Duration(milliseconds: 60),
      );
      final out = await run(c);
      expect((out[0] as ChatFallback).model, 'gemini-3.5-flash-lite');
      expect((out[1] as ChatText).text, 'OK.');
    });

    test('chờ byte đầu dài hơn khoảng lặng: mảnh đầu đến sau idle nhưng trước first → vẫn nhận', () async {
      final ctl = StreamController<List<int>>();
      final mock = MockClient.streaming((r, b) async => ok(ctl.stream));
      final c = GeminiClient(
        client: mock,
        keyStore: keys,
        timeout: const Duration(milliseconds: 40),
        firstByteTimeout: const Duration(milliseconds: 400),
        fallbackModel: null,
      );
      final f = run(c);
      await Future<void>.delayed(const Duration(milliseconds: 120)); // > idle, < first
      ctl.add(utf8.encode(sse([textChunk('Chào', finish: 'STOP')])));
      final out = await f;
      await ctl.close();
      expect((out.first as ChatText).text, 'Chào');
      expect(out.last, isA<ChatFinish>());
    });

    test('đang nhận mà im lặng quá hạn giữa chừng → giữ phần đã nhận rồi báo timeout', () async {
      final ctl = StreamController<List<int>>();
      final mock = MockClient.streaming((r, b) async => ok(ctl.stream));
      final c = GeminiClient(client: mock, keyStore: keys, timeout: const Duration(milliseconds: 40));
      final f = run(c);
      ctl.add(utf8.encode(sse([textChunk('abc')])));
      final out = await f;
      await ctl.close();
      expect((out.first as ChatText).text, 'abc');
      expect((out.last as ChatError).code, ChatErrorCode.timeout);
    });

    test('stream đóng sớm không có finishReason → network, phần đã nhận vẫn còn', () async {
      final mock = MockClient.streaming((r, b) async => ok(Stream.value(utf8.encode(sse([textChunk('dở')])))));
      final out = await run(GeminiClient(client: mock, keyStore: keys));
      expect((out.first as ChatText).text, 'dở');
      expect((out.last as ChatError).code, ChatErrorCode.network);
    });

    test('stream lỗi giữa chừng → có mã lỗi, không ném ngoại lệ', () async {
      final ctl = StreamController<List<int>>();
      final mock = MockClient.streaming((r, b) async => ok(ctl.stream));
      final f = run(GeminiClient(client: mock, keyStore: keys));
      ctl.add(utf8.encode(sse([textChunk('x')])));
      ctl.addError(const FormatException('rst'));
      final out = await f;
      expect((out.last as ChatError).code, ChatErrorCode.other);
    });

    test('JSON hỏng trong stream → badResponse', () async {
      final mock = MockClient.streaming((r, b) async => ok(Stream.value(utf8.encode('data: {khong-phai-json\n\n'))));
      final out = await run(GeminiClient(client: mock, keyStore: keys));
      expect((out.single as ChatError).code, ChatErrorCode.badResponse);
    });

    test('bị chặn bởi promptFeedback → ChatBlocked rồi kết thúc', () async {
      final body = sse([
        {
          'promptFeedback': {'blockReason': 'SAFETY'},
        },
      ]);
      final mock = MockClient.streaming((r, b) async => ok(Stream.value(utf8.encode(body))));
      expect((await run(GeminiClient(client: mock, keyStore: keys))).single, isA<ChatBlocked>());
    });

    test('huỷ subscription kích hoạt abort của request', () async {
      Future<void>? trigger;
      final ctl = StreamController<List<int>>();
      final mock = MockClient.streaming((r, b) async {
        trigger = (r as http.Abortable).abortTrigger;
        return ok(ctl.stream);
      });
      final got = Completer<void>();
      final sub = GeminiClient(client: mock, keyStore: keys).stream(req()).listen((d) {
        if (!got.isCompleted) got.complete();
      });
      ctl.add(utf8.encode(sse([textChunk('a')])));
      await got.future;
      var aborted = false;
      unawaited(trigger!.then((_) => aborted = true));
      await sub.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(aborted, isTrue);
      await ctl.close();
    });

    test('lỗi trả về không bao giờ chứa key', () async {
      final mock = MockClient.streaming(
        (r, b) async => http.StreamedResponse(Stream.value(utf8.encode(errBody(400, 'X', 'bad $_key'))), 400),
      );
      final out = await run(GeminiClient(client: mock, keyStore: keys));
      expect(out.single.toString(), isNot(contains(_key)));
    });
  });

  group('checkChatConnection', () {
    test('thành công khi có chữ/kết thúc; lỗi trả mã lỗi', () async {
      final body = sse([textChunk('OK', finish: 'STOP')]);
      final good = MockClient.streaming((r, b) async => ok(Stream.value(utf8.encode(body))));
      expect(await checkChatConnection(GeminiClient(client: good, keyStore: MemoryApiKeyStore(_key)), 'm'), isNull);
      final bad = MockClient.streaming((r, b) async => http.StreamedResponse(Stream.value(utf8.encode('{}')), 403));
      final err = await checkChatConnection(GeminiClient(client: bad, keyStore: MemoryApiKeyStore(_key)), 'm');
      expect(err!.code, ChatErrorCode.invalidKey);
      final none = await checkChatConnection(GeminiClient(client: good, keyStore: MemoryApiKeyStore()), 'm');
      expect(none!.code, ChatErrorCode.noKey);
    });
  });

  test('maskApiKey: tối đa 4 ký tự cuối, key ngắn không lộ gì', () {
    expect(maskApiKey(_key), endsWith('wxyz'));
    expect(maskApiKey(_key), isNot(contains('test-only')));
    expect(maskApiKey(_key).length, 12);
    expect(maskApiKey('abc'), '••••••••');
    expect(maskApiKey(''), '');
  });
}
