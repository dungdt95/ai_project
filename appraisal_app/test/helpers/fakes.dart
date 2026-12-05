import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/ai/secure_key_store.dart';
import 'package:appraisal_app/core/utils/clock.dart';
import 'package:dio/dio.dart';

class FakeClock implements Clock {
  FakeClock(DateTime start) : _ms = start.millisecondsSinceEpoch;

  int _ms;

  void advance(Duration d) => _ms += d.inMilliseconds;

  @override
  int nowMs() => _ms;

  @override
  DateTime now() => DateTime.fromMillisecondsSinceEpoch(_ms);
}

class MemoryKeyStore implements SecureKeyStore {
  MemoryKeyStore([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String key) async => value = key.trim();

  @override
  Future<void> delete() async => value = null;
}

/// Một phản hồi giả của Gemini: [status] + [body], hoặc lỗi mạng khi [networkError].
class FakeReply {
  const FakeReply(this.status, this.body) : networkError = false;
  const FakeReply.network() : status = 0, body = '', networkError = true;

  /// Phản hồi 200 với một đoạn text của model.
  factory FakeReply.text(String text) => FakeReply(
    200,
    jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': text},
            ],
          },
        },
      ],
    }),
  );

  final int status;
  final String body;
  final bool networkError;
}

/// Adapter Dio giả: ghi lại request, trả lần lượt các [replies] (cái cuối lặp lại).
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.replies);

  final List<FakeReply> replies;
  final List<RequestOptions> requests = [];
  final List<Object?> bodies = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    bodies.add(options.data);
    final i = requests.length - 1;
    final reply = replies[i < replies.length ? i : replies.length - 1];
    if (reply.networkError) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: const SocketException('no route'),
      );
    }
    return ResponseBody.fromString(
      reply.body,
      reply.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

GeminiClient fakeGeminiClient(FakeAdapter adapter) {
  final dio = GeminiClient.createDio()..httpClientAdapter = adapter;
  return GeminiClient(dio, delay: (_) async {});
}
