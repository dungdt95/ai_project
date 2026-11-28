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

/// Thời gian chờ kết nối và giữa 2 mảnh dữ liệu (kế hoạch §1.5: timeout 30 s).
const geminiTimeout = Duration(seconds: 30);

/// Gọi `streamGenerateContent?alt=sse` của Gemini. Key chỉ đi trong header `x-goog-api-key`.
class GeminiClient implements ChatLlmClient {
  GeminiClient({
    required this.client,
    required this.keyStore,
    this.timeout = geminiTimeout,
    this.fallbackModel = liteChatModel,
  });

  /// Model dự phòng khi model chính trả 503 (quá tải, rất hay gặp ở free tier). `null` = không tự chuyển.
  final String? fallbackModel;

  final http.Client client;
  final ApiKeyStore keyStore;
  final Duration timeout;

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
      if (!sawText && d is ChatError && d.httpStatus == 503 && fb != null && request.model != fb) {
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
        res = await client.send(req).timeout(timeout);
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
        final events = parseSseData(res.stream.timeout(timeout));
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
