import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

const _key = 'SECRET-KEY-123';

Future<Object?> call(GeminiClient c, {CancelToken? token}) =>
    c.generateStructured<Object?>(
      apiKey: _key,
      model: 'gemini-test',
      prompt: 'p',
      schema: const {'type': 'OBJECT'},
      cancelToken: token,
      parse: (j) {
        if (j is! Map || j['ok'] != true) throw const FormatException('sai');
        return j;
      },
    );

GeminiClient clientWith(HttpClientAdapter a, {List<Duration>? delays}) =>
    GeminiClient(
      GeminiClient.createDio()..httpClientAdapter = a,
      delay: (d) async => delays?.add(d),
    );

/// Adapter chạy hàm tuỳ ý cho từng request.
class ScriptAdapter implements HttpClientAdapter {
  ScriptAdapter(this.onFetch);

  final Future<ResponseBody> Function(
    int index,
    RequestOptions options,
    Future<void>? cancelFuture,
  )
  onFetch;
  int count = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => onFetch(count++, options, cancelFuture);

  @override
  void close({bool force = false}) {}
}

ResponseBody json(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

Future<AiException> failure(Future<Object?> f) async {
  try {
    await f;
  } on AiException catch (e) {
    return e;
  }
  fail('không ném AiException');
}

void main() {
  group('503 (máy chủ bận)', () {
    test(
      'hai lần liên tiếp -> thông báo bận (503), đúng 2 request, 1 lần chờ',
      () async {
        final a = FakeAdapter([const FakeReply(503, '{}')]);
        final delays = <Duration>[];
        final e = await failure(call(clientWith(a, delays: delays)));
        expect(e.message, contains('bận'));
        expect(e.message, contains('503'));
        expect(e.statusCode, isNull);
        expect(a.requests, hasLength(2));
        expect(delays, hasLength(1));
      },
    );

    test('503 rồi 200: thành công, key gửi ở cả hai request', () async {
      final a = FakeAdapter([
        const FakeReply(503, '{}'),
        FakeReply.text('{"ok":true}'),
      ]);
      expect(await call(clientWith(a)), {'ok': true});
      expect(a.requests, hasLength(2));
      for (final r in a.requests) {
        expect(r.headers['x-goog-api-key'], _key);
        expect(r.uri.toString(), isNot(contains(_key)));
      }
    });

    test(
      '503 rồi JSON hỏng rồi JSON hỏng: tổng 3 request, báo định dạng',
      () async {
        final a = FakeAdapter([
          const FakeReply(503, '{}'),
          FakeReply.text('hỏng'),
          FakeReply.text('vẫn hỏng'),
        ]);
        final e = await failure(call(clientWith(a)));
        expect(e.message, contains('chưa đúng định dạng'));
        expect(a.requests, hasLength(3));
      },
    );

    test('503 rồi JSON hỏng rồi 200 đúng: tổng 3 request', () async {
      final a = FakeAdapter([
        const FakeReply(503, '{}'),
        FakeReply.text('hỏng'),
        FakeReply.text('{"ok":true}'),
      ]);
      expect(await call(clientWith(a)), {'ok': true});
      expect(a.requests, hasLength(3));
    });

    test(
      'JSON hỏng rồi 503 rồi 503: lần thử JSON vẫn được retry 503 một lần',
      () async {
        final a = FakeAdapter([
          FakeReply.text('hỏng'),
          const FakeReply(503, '{}'),
          const FakeReply(503, '{}'),
        ]);
        final e = await failure(call(clientWith(a)));
        expect(e.message, contains('bận'));
        expect(a.requests, hasLength(3));
      },
    );

    test('503 mỗi lần: không quá 4 request kể cả khi xen JSON hỏng', () async {
      final a = FakeAdapter([
        const FakeReply(503, '{}'),
        FakeReply.text('x'),
        const FakeReply(503, '{}'),
        const FakeReply(503, '{}'),
        FakeReply.text('{"ok":true}'),
      ]);
      await failure(call(clientWith(a)));
      expect(a.requests.length, lessThanOrEqualTo(4));
    });

    test('502/504 không tự thử lại', () async {
      for (final code in [502, 504, 500]) {
        final a = FakeAdapter([FakeReply(code, '{}')]);
        final e = await failure(call(clientWith(a)));
        expect(e.message, contains('$code'));
        expect(a.requests, hasLength(1), reason: '$code');
      }
    });

    test('huỷ trong lúc chờ retry 503: AiCancelledException, không request thứ hai', () async {
      final a = FakeAdapter([
        const FakeReply(503, '{}'),
        FakeReply.text('{"ok":true}'),
      ]);
      final token = CancelToken();
      final client = GeminiClient(
        GeminiClient.createDio()..httpClientAdapter = a,
        delay: (_) async => token.cancel(),
      );
      await expectLater(
        call(client, token: token),
        throwsA(isA<AiCancelledException>()),
      );
      expect(a.requests, hasLength(1));
    });

    test('huỷ khi request đang bay: AiCancelledException', () async {
      final entered = Completer<void>();
      final adapter = ScriptAdapter((i, o, cancel) async {
        entered.complete();
        await cancel;
        throw DioException.requestCancelled(requestOptions: o, reason: 'user');
      });
      final token = CancelToken();
      final f = call(clientWith(adapter), token: token);
      await entered.future;
      token.cancel();
      await expectLater(f, throwsA(isA<AiCancelledException>()));
      expect(adapter.count, 1);
    });

    test('token đã huỷ từ trước: không gọi mạng', () async {
      final a = FakeAdapter([FakeReply.text('{"ok":true}')]);
      final token = CancelToken()..cancel();
      await expectLater(
        call(clientWith(a), token: token),
        throwsA(isA<AiCancelledException>()),
      );
      expect(a.requests, isEmpty);
    });
  });

  group('429 / 401 / 403 / timeout', () {
    test('429: hạn mức, không retry, không chờ', () async {
      final a = FakeAdapter([const FakeReply(429, '{}')]);
      final delays = <Duration>[];
      final e = await failure(call(clientWith(a, delays: delays)));
      expect(e.message, contains('429'));
      expect(e.message, contains('hạn mức'));
      expect(a.requests, hasLength(1));
      expect(delays, isEmpty);
    });

    test('401/403: có statusCode để UI điều hướng, không retry', () async {
      for (final code in [401, 403]) {
        final a = FakeAdapter([FakeReply(code, '{}')]);
        final e = await failure(call(clientWith(a)));
        expect(e.statusCode, code);
        expect(e.message, contains('Cài đặt AI'));
        expect(a.requests, hasLength(1));
      }
    });

    test(
      'timeout các loại: thông báo chậm, không retry, không lộ key',
      () async {
        for (final t in [
          DioExceptionType.connectionTimeout,
          DioExceptionType.sendTimeout,
          DioExceptionType.receiveTimeout,
        ]) {
          final a = ScriptAdapter(
            (i, o, c) async => throw DioException(
              requestOptions: o,
              type: t,
              message: 'timeout key=$_key',
            ),
          );
          final e = await failure(call(clientWith(a)));
          expect(e.message, contains('quá chậm'), reason: '$t');
          expect(e.message, isNot(contains(_key)));
          expect(a.count, 1, reason: '$t');
        }
      },
    );

    test('TimeoutException thô từ adapter vẫn thành AiException', () async {
      final a = ScriptAdapter((i, o, c) async => throw TimeoutException('x'));
      final e = await failure(call(clientWith(a)));
      expect(e.message, isNotEmpty);
      expect(e.message, isNot(contains(_key)));
    });

    test(
      'SocketException thô và badCertificate/unknown -> tiếng Việt',
      () async {
        for (final err in [
          DioException(
            requestOptions: RequestOptions(),
            type: DioExceptionType.badCertificate,
          ),
          DioException(
            requestOptions: RequestOptions(),
            type: DioExceptionType.unknown,
            error: const SocketException('x'),
          ),
        ]) {
          final a = ScriptAdapter((i, o, c) async => throw err);
          final e = await failure(call(clientWith(a)));
          expect(e.message, isNotEmpty);
          expect(a.count, 1);
        }
      },
    );
  });

  group('phản hồi bị chặn / không dùng được', () {
    Map<String, Object?> blocked(String reason) => {
      'promptFeedback': {'blockReason': reason},
    };

    test('promptFeedback.blockReason (SAFETY/OTHER/BLOCKLIST): thông báo từ chối, 1 request', () async {
      for (final reason in [
        'SAFETY',
        'OTHER',
        'BLOCKLIST',
        'PROHIBITED_CONTENT',
      ]) {
        final a = FakeAdapter([FakeReply(200, jsonEncode(blocked(reason)))]);
        final e = await failure(call(clientWith(a)));
        expect(e.message, contains('từ chối'), reason: reason);
        expect(a.requests, hasLength(1), reason: reason);
      }
    });

    test('candidate finishReason SAFETY không có nội dung: thông báo từ chối, không retry', () async {
      final a = FakeAdapter([
        FakeReply(
          200,
          jsonEncode({
            'candidates': [
              {'finishReason': 'SAFETY'},
            ],
          }),
        ),
      ]);
      final e = await failure(call(clientWith(a)));
      expect(e.message, isNot(contains('chưa đúng định dạng')));
      expect(e.message, contains('từ chối'));
      expect(a.requests, hasLength(1));
    });

    test('candidates rỗng / thiếu / parts không phải text -> retry rồi báo định dạng', () async {
      for (final body in [
        <String, Object?>{},
        {'candidates': <Object?>[]},
        {
          'candidates': [
            {
              'content': {'parts': []},
            },
          ],
        },
        {
          'candidates': [
            {
              'content': {
                'parts': [
                  {'inline_data': {}},
                ],
              },
            },
          ],
        },
        {
          'candidates': ['x'],
        },
        {
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '   '},
                ],
              },
            },
          ],
        },
      ]) {
        final a = FakeAdapter([FakeReply(200, jsonEncode(body))]);
        final e = await failure(call(clientWith(a)));
        expect(e.message, contains('chưa đúng định dạng'), reason: '$body');
        expect(a.requests, hasLength(2), reason: '$body');
      }
    });

    test(
      'body 200 không phải JSON object (mảng, HTML) -> báo định dạng',
      () async {
        for (final body in ['[1]', '', 'null']) {
          final a = FakeAdapter([FakeReply(200, body)]);
          final e = await failure(call(clientWith(a)));
          expect(e.message, contains('chưa đúng định dạng'), reason: body);
        }
      },
    );

    test('body 200 là HTML: AiException tiếng Việt, không lộ key', () async {
      final a = FakeAdapter([FakeReply(200, '<html>502</html>')]);
      final e = await failure(call(clientWith(a)));
      expect(e.message, isNotEmpty);
      expect(e.message, isNot(contains(_key)));
    });

    test('nhiều parts text được nối lại', () async {
      final a = FakeAdapter([
        FakeReply(
          200,
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': '{"ok":'},
                    {'text': 'true}'},
                  ],
                },
              },
            ],
          }),
        ),
      ]);
      expect(await call(clientWith(a)), {'ok': true});
    });
  });

  group('không lộ key', () {
    test('mọi mã lỗi HTTP, kể cả khi body máy chủ chứa key', () async {
      final body = jsonEncode({
        'error': {'message': 'API key not valid: $_key', 'status': 'X'},
      });
      for (final code in [400, 401, 403, 404, 429, 500, 502, 503, 504, 418]) {
        final a = FakeAdapter([FakeReply(code, body)]);
        final e = await failure(call(clientWith(a)));
        expect(e.message, isNot(contains(_key)), reason: '$code');
        expect(e.toString(), isNot(contains(_key)), reason: '$code');
      }
    });

    test('friendlyAiError với mọi DioExceptionType và lỗi lạ', () {
      final ro = RequestOptions(
        path: '/x?key=$_key',
        headers: {'x-goog-api-key': _key},
      );
      final errors = <Object>[
        for (final t in DioExceptionType.values)
          DioException(requestOptions: ro, type: t, message: _key, error: _key),
        StateError(_key),
        Exception(_key),
        FormatException(_key),
        const SocketException(_key),
        TimeoutException(_key),
        const HttpException(_key),
      ];
      for (final err in errors) {
        final e = friendlyAiError(err);
        expect(e.message, isNotEmpty, reason: '$err');
        expect(e.message, isNot(contains(_key)), reason: '$err');
        expect(e.message, isNot(contains('key=')), reason: '$err');
      }
    });

    test(
      'friendlyAiError: AiException truyền nguyên, huỷ -> AiCancelledException',
      () {
        const own = AiException('x');
        expect(identical(friendlyAiError(own), own), isTrue);
        final cancel = DioException.requestCancelled(
          requestOptions: RequestOptions(),
          reason: 'r',
        );
        expect(friendlyAiError(cancel), isA<AiCancelledException>());
      },
    );

    test('listModels: lỗi không lộ key, không retry 503', () async {
      final a = FakeAdapter([const FakeReply(503, '{}')]);
      final e = await failure(clientWith(a).listModels(apiKey: _key));
      expect(e.message, isNot(contains(_key)));
      expect(a.requests, hasLength(1));
    });

    test('listModels: phản hồi lạ -> rỗng, không crash', () async {
      for (final body in [
        '[]',
        '{"models":"x"}',
        '{"models":[1,null,{"name":5}]}',
      ]) {
        final a = FakeAdapter([FakeReply(200, body)]);
        expect(await clientWith(a).listModels(apiKey: _key), isEmpty);
      }
    });
  });

  group('tham số đầu vào', () {
    test('tên model không hợp lệ: lỗi, không gọi mạng', () async {
      for (final m in [
        '',
        'a/b',
        'a b',
        'm?key=$_key',
        '../x',
        'm:generateContent',
      ]) {
        final a = FakeAdapter([FakeReply.text('{"ok":true}')]);
        final e = await failure(
          clientWith(a).generateStructured<Object?>(
            apiKey: _key,
            model: m,
            prompt: 'p',
            schema: const {},
            parse: (j) => j,
          ),
        );
        expect(e.message, isNot(contains(_key)));
        expect(a.requests, isEmpty, reason: m);
      }
    });

    test('key có khoảng trắng hai đầu được cắt trong header', () async {
      final a = FakeAdapter([FakeReply.text('{"ok":true}')]);
      await clientWith(a).generateStructured<Object?>(
        apiKey: '  $_key \n',
        model: 'm',
        prompt: 'p',
        schema: const {},
        parse: (j) => j,
      );
      expect(a.requests.single.headers['x-goog-api-key'], _key);
    });

    test('systemInstruction rỗng không được gửi', () async {
      final a = FakeAdapter([FakeReply.text('{"ok":true}')]);
      await clientWith(a).generateStructured<Object?>(
        apiKey: 'k',
        model: 'm',
        prompt: 'p',
        schema: const {},
        systemInstruction: '',
        parse: (j) => j,
      );
      expect(
        (a.bodies.single! as Map).containsKey('systemInstruction'),
        isFalse,
      );
    });
  });
}
