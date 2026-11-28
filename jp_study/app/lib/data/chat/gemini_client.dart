import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../settings/settings_repository.dart' show isValidChatModel, liteChatModel;
import 'api_key_store.dart';
import 'chat_llm_client.dart';
import 'chat_models.dart';
import 'gemini_events.dart';
import 'sse_parser.dart';

const geminiHost = 'generativelanguage.googleapis.com';

/// Thời gian lặng tối đa giữa 2 mảnh dữ liệu khi đã bắt đầu trả lời (kế hoạch §1.5: 30 s).
const geminiTimeout = Duration(seconds: 30);

/// Thời gian chờ byte đầu tiên: model Gemini 3.x "suy nghĩ" ngầm trước khi gửi chữ, lúc đông người dùng có thể
/// vượt 30 s (đã gặp thật với gemini-3.8-flash).
const geminiFirstByteTimeout = Duration(seconds: 90);

/// Gọi `streamGenerateContent?alt=sse` của Gemini. Key chỉ đi trong header `x-goog-api-key`.
class GeminiClient implements ChatLlmClient {
  GeminiClient({
    required this.client,
    required this.keyStore,
    this.timeout = geminiTimeout,
    Duration? firstByteTimeout,
    this.fallbackModel = liteChatModel,
  }) : firstByteTimeout = firstByteTimeout ?? (timeout < geminiTimeout ? timeout : geminiFirstByteTimeout);

  /// Model dự phòng khi model chính quá tải (503) hoặc quá hạn chờ byte đầu. `null` = không tự chuyển.
  final String? fallbackModel;

  final http.Client client;
  final ApiKeyStore keyStore;

  /// Lặng tối đa giữa 2 mảnh khi đang trả lời.
  final Duration timeout;

  /// Chờ tối đa tới byte đầu tiên (header + mảnh đầu).
  final Duration firstByteTimeout;

  /// URL không chứa key (và không có query nào khác ngoài `alt=sse`).
  static Uri endpoint(String model) =>
      Uri.https(geminiHost, '/v1beta/models/$model:streamGenerateContent', const {'alt': 'sse'});

  /// Thân yêu cầu theo đúng định dạng đã xác minh của Gemini.
  static Map<String, Object?> buildBody(ChatRequest r) => {
    'systemInstruction': {
      'parts': [
        {'text': r.systemPrompt},
      ],
    },
    'contents': [
      for (final t in r.turns)
        {
          'role': t.isUser ? 'user' : 'model',
          'parts': [
            {'text': t.text},
          ],
        },
    ],
    'generationConfig': {'maxOutputTokens': r.maxOutputTokens},
  };

  /// Gọi model đã chọn; nếu nó trả 503 trước khi có chữ nào thì báo [ChatFallback] và gọi lại 1 lần bằng
  /// [fallbackModel] (Google trả 503 UNAVAILABLE "high demand" khi model quá tải).
  @override
  Stream<ChatDelta> stream(ChatRequest request) async* {
    final fb = fallbackModel;
    var sawText = false;
    await for (final d in _streamOnce(request)) {
      final overloaded = d is ChatError && (d.httpStatus == 503 || d.code == ChatErrorCode.timeout);
      if (!sawText && overloaded && fb != null && request.model != fb) {
        yield ChatFallback(fb);
        yield* _streamOnce(
          ChatRequest(
            model: fb,
            systemPrompt: request.systemPrompt,
            turns: request.turns,
            maxOutputTokens: request.maxOutputTokens,
          ),
        );
        return;
      }
      if (d is ChatText) sawText = true;
      yield d;
    }
  }

  Stream<ChatDelta> _streamOnce(ChatRequest request) async* {
    if (!isValidChatModel(request.model)) {
      yield const ChatError(ChatErrorCode.modelNotFound);
      return;
    }
    final key = await keyStore.read();
    if (key == null || key.isEmpty) {
      yield const ChatError(ChatErrorCode.noKey);
      return;
    }
    final abort = Completer<void>();
    try {
      final req = http.AbortableRequest('POST', endpoint(request.model), abortTrigger: abort.future)
        ..headers['x-goog-api-key'] = key
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(buildBody(request));
      final http.StreamedResponse res;
      try {
        res = await client.send(req).timeout(firstByteTimeout);
      } on Object catch (e) {
        yield ChatError(_codeOf(e), detail: _detailOf(e));
        return;
      }
      if (res.statusCode != 200) {
        final body = await _readBody(res);
        yield errorFromGeminiBody(res.statusCode, body);
        return;
      }
      var finished = false;
      try {
        final events = parseSseData(withStreamTimeouts(res.stream, first: firstByteTimeout, idle: timeout));
        await for (final payload in events) {
          for (final d in parseGeminiPayload(payload)) {
            yield d;
            if (d is ChatFinish || d is ChatBlocked || d is ChatError) finished = true;
          }
          if (finished) break;
        }
      } on Object catch (e) {
        yield ChatError(_codeOf(e), detail: _detailOf(e));
        return;
      }
      // Luồng đóng mà chưa có dấu hiệu kết thúc: coi là đứt giữa chừng.
      if (!finished) yield const ChatError(ChatErrorCode.network, httpStatus: 200, detail: 'stream_closed');
    } finally {
      if (!abort.isCompleted) abort.complete(); // huỷ/đóng: cắt kết nối đang mở
    }
  }

  Future<String> _readBody(http.StreamedResponse res) async {
    try {
      final bytes = await res.stream.toBytes().timeout(timeout);
      return utf8.decode(bytes, allowMalformed: true);
    } on Object {
      return '';
    }
  }

  /// Mô tả ngắn để chẩn đoán: loại exception (+ mã lỗi hệ điều hành nếu có). Không lấy `message` tự do.
  static String _detailOf(Object e) {
    if (e is SocketException) {
      final os = e.osError;
      return os == null ? 'SocketException' : 'SocketException errno ${os.errorCode}';
    }
    if (e is TlsException) return 'TlsException';
    if (e is TimeoutException) return 'timeout';
    return e.runtimeType.toString();
  }

  static ChatErrorCode _codeOf(Object e) {
    if (e is TimeoutException) return ChatErrorCode.timeout;
    if (e is SocketException || e is http.ClientException || e is HttpException || e is TlsException) {
      return ChatErrorCode.network;
    }
    return ChatErrorCode.other;
  }
}

/// Bọc stream byte với 2 mức thời gian chờ: [first] tới mảnh đầu tiên, [idle] giữa các mảnh sau. Quá hạn →
/// lỗi [TimeoutException] và huỷ stream gốc.
Stream<T> withStreamTimeouts<T>(Stream<T> source, {required Duration first, required Duration idle}) {
  late final StreamController<T> out;
  StreamSubscription<T>? sub;
  Timer? timer;
  void arm(Duration d) {
    timer?.cancel();
    timer = Timer(d, () {
      out.addError(TimeoutException('Không nhận được dữ liệu', d));
      sub?.cancel();
      out.close();
    });
  }

  out = StreamController<T>(
    onListen: () {
      arm(first);
      sub = source.listen(
        (x) {
          arm(idle);
          out.add(x);
        },
        onError: out.addError,
        onDone: () {
          timer?.cancel();
          out.close();
        },
      );
    },
    onPause: () => sub?.pause(),
    onResume: () => sub?.resume(),
    onCancel: () async {
      timer?.cancel();
      await sub?.cancel();
    },
  );
  return out.stream;
}
