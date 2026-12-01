import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Chuỗi model dự phòng mặc định (model đầu: bản lite đã kiểm chứng 10/10).
const List<String> kDefaultGeminiModels = [
  'gemini-flash-lite-latest',
  'gemini-3.5-flash',
  'gemini-3.8-flash',
];

/// Loại lỗi để UI quyết định xử lý.
enum GeminiErrorKind {
  /// Key sai/bị từ chối/yêu cầu không hợp lệ (400/401/403): dừng ngay.
  invalidKey,

  /// Dịch vụ quá tải/hết hạn mức/mất mạng/timeout sau khi đã thử hết chuỗi
  /// model: UI nên đưa ảnh vào hàng đợi "quét sau".
  temporary,

  /// Chưa cấu hình (thiếu key/model).
  notConfigured,

  /// Ảnh đầu vào không đọc được.
  badInput,
}

class GeminiException implements Exception {
  final GeminiErrorKind kind;
  final String message; // tiếng Việt, KHÔNG chứa API key
  GeminiException(this.kind, this.message);

  bool get isTemporary => kind == GeminiErrorKind.temporary;

  @override
  String toString() => message;
}

/// Một lần AI gọi hàm (để hiển thị minh bạch cho người dùng).
class GeminiToolCall {
  final String name;
  final Map<String, dynamic> args;
  const GeminiToolCall(this.name, this.args);
}

/// Hàm app thực thi khi AI yêu cầu (chỉ đọc). Kết quả là JSON gọn.
typedef GeminiToolExecutor = Future<Map<String, dynamic>> Function(
    String name, Map<String, dynamic> args);

class GeminiToolResult {
  final String text;
  final String model;
  final List<GeminiToolCall> calls;

  /// Toàn bộ hội thoại (gồm lượt gọi hàm) để nối tiếp ở câu hỏi sau.
  final List<Map<String, dynamic>> contents;
  GeminiToolResult(this.text, this.model, this.calls, this.contents);
}

class GeminiJsonResult {
  final Map<String, dynamic> json;
  final String model; // model thực sự đã trả lời
  GeminiJsonResult(this.json, this.model);
}

/// Client Gemini (generateContent) với chuỗi model dự phòng.
///
/// Mỗi lần gọi timeout [timeout] (30s), tối đa [attemptsPerModel] lần/model
/// cho lỗi tạm (503/timeout/mạng); 429/404 chuyển model ngay. Tổng thời gian
/// không quá [totalBudget]. 400/401/403 -> dừng với [GeminiErrorKind.invalidKey].
/// API key chỉ nằm trong header, không bao giờ log hay đưa vào thông báo lỗi.
class GeminiClient {
  static const String baseUrl =
      'https://generativelanguage.googleapis.com/v1beta/models';

  final http.Client _http;
  final Duration timeout;
  final Duration totalBudget;
  final int attemptsPerModel;
  final Future<void> Function(Duration) _delay;
  final Duration retryDelay;

  GeminiClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
    this.totalBudget = const Duration(seconds: 90),
    this.attemptsPerModel = 2,
    this.retryDelay = const Duration(seconds: 2),
    Future<void> Function(Duration)? delay,
  })  : _http = client ?? http.Client(),
        _delay = delay ?? Future.delayed;

  /// Gửi ảnh + prompt, ép trả JSON theo [responseSchema].
  Future<GeminiJsonResult> generateJsonFromImage({
    required String apiKey,
    required List<String> models,
    required Uint8List imageBytes,
    required String prompt,
    required Map<String, dynamic> responseSchema,
    String mimeType = 'image/jpeg',
  }) {
    return _run(
      apiKey: apiKey,
      models: models,
      body: {
        'contents': [
          {
            'parts': [
              {
                'inline_data': {
                  'mime_type': mimeType,
                  'data': base64Encode(imageBytes),
                }
              },
              {'text': prompt}
            ]
          }
        ],
        'generationConfig': {
          'responseMimeType': 'application/json',
          'responseSchema': responseSchema,
          'temperature': 0,
        },
      },
      parse: (text) {
        final decoded = jsonDecode(text);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('không phải JSON object');
        }
        return decoded;
      },
    ).then((r) => GeminiJsonResult(r.value, r.model));
  }

  /// Gửi prompt văn bản, trả về text (dùng cho "Kiểm tra kết nối").
  Future<String> generateText({
    required String apiKey,
    required List<String> models,
    required String prompt,
  }) async {
    final r = await _run<String>(
      apiKey: apiKey,
      models: models,
      body: {
        'contents': [
          {
            'parts': [
              {'text': prompt}
            ]
          }
        ],
        'generationConfig': {'temperature': 0},
      },
      parse: (t) => t,
    );
    return r.value;
  }

  /// Hỏi đáp có Function Calling: AI gọi các hàm trong [functionDeclarations],
  /// app chạy qua [executor] rồi gửi kết quả lại, lặp tối đa [maxRounds] lượt
  /// gọi hàm. Quá giới hạn -> một lượt cuối cấm gọi hàm để AI trả lời bằng chữ.
  /// [contents] là hội thoại đã có (kể cả tin mới nhất của người dùng).
  Future<GeminiToolResult> generateWithTools({
    required String apiKey,
    required List<String> models,
    required String systemPrompt,
    required List<Map<String, dynamic>> contents,
    required List<Map<String, dynamic>> functionDeclarations,
    required GeminiToolExecutor executor,
    int maxRounds = 5,
  }) async {
    final convo = List<Map<String, dynamic>>.of(contents);
    final calls = <GeminiToolCall>[];
    var chain = models;
    for (var round = 0;; round++) {
      final forceText = round >= maxRounds;
      final r = await _run<Map<String, dynamic>>(
        apiKey: apiKey,
        models: chain,
        retryHint: 'Hãy thử lại sau ít phút.',
        body: {
          'system_instruction': {
            'parts': [
              {'text': systemPrompt}
            ]
          },
          'contents': convo,
          'tools': [
            {'functionDeclarations': functionDeclarations}
          ],
          if (forceText)
            'toolConfig': {
              'functionCallingConfig': {'mode': 'NONE'}
            },
          'generationConfig': {'temperature': 0},
        },
        parseJson: (j) {
          final content =
              Map<String, dynamic>.from(j['candidates'][0]['content'] as Map);
          final parts = content['parts'] as List;
          final hasCall = parts.any((p) => p is Map && p['functionCall'] != null);
          final hasText = parts.any((p) =>
              p is Map &&
              p['thought'] != true &&
              (p['text'] as String?)?.isNotEmpty == true);
          if (forceText && hasCall) {
            throw const FormatException('AI vẫn gọi hàm sau giới hạn');
          }
          if (!hasCall && !hasText) {
            throw const FormatException('không có nội dung');
          }
          return content;
        },
      );
      final content = r.value;
      final parts = (content['parts'] as List).whereType<Map>().toList();
      final fcs = parts.where((p) => p['functionCall'] != null).toList();
      chain = [r.model, ...models.where((m) => m != r.model)];
      if (fcs.isEmpty) {
        final text = parts
            .where((p) => p['thought'] != true)
            .map((p) => (p['text'] ?? '').toString())
            .join()
            .trim();
        convo.add({'role': 'model', 'parts': content['parts']});
        return GeminiToolResult(text, r.model, calls, convo);
      }
      // Giữ nguyên parts của AI (kể cả chữ ký suy luận) khi gửi lại.
      convo.add({'role': 'model', 'parts': content['parts']});
      final responses = <Map<String, dynamic>>[];
      for (final p in fcs) {
        final fc = Map<String, dynamic>.from(p['functionCall'] as Map);
        final name = (fc['name'] ?? '').toString();
        final args = fc['args'] is Map
            ? Map<String, dynamic>.from(fc['args'] as Map)
            : <String, dynamic>{};
        calls.add(GeminiToolCall(name, args));
        Map<String, dynamic> out;
        try {
          out = await executor(name, args);
        } catch (_) {
          out = {'error': 'Không chạy được hàm $name.'};
        }
        responses.add({
          'functionResponse': {'name': name, 'response': out}
        });
      }
      convo.add({'role': 'user', 'parts': responses});
    }
  }

  Future<_Parsed<T>> _run<T>({
    required String apiKey,
    required List<String> models,
    required Map<String, dynamic> body,
    T Function(String text)? parse,
    T Function(Map<String, dynamic> json)? parseJson,
    String retryHint = 'Ảnh sẽ được lưu để quét lại sau.',
  }) async {
    if (apiKey.trim().isEmpty) {
      throw GeminiException(GeminiErrorKind.notConfigured,
          'Chưa nhập API key. Vào Cài đặt > Trợ lý AI để nhập.');
    }
    final list = models.map((m) => m.trim()).where((m) => m.isNotEmpty).toList();
    if (list.isEmpty) {
      throw GeminiException(GeminiErrorKind.notConfigured,
          'Chưa có model AI nào. Vào Cài đặt > Trợ lý AI để cấu hình.');
    }

    final watch = Stopwatch()..start();
    final encoded = jsonEncode(body);
    var lastReason = 'không rõ nguyên nhân';

    for (final model in list) {
      for (var attempt = 0; attempt < attemptsPerModel; attempt++) {
        final remaining = totalBudget - watch.elapsed;
        if (remaining <= Duration.zero) {
          throw _temporary('quá thời gian chờ ($lastReason)', retryHint);
        }
        final callTimeout = remaining < timeout ? remaining : timeout;

        http.Response res;
        try {
          res = await _http
              .post(
                Uri.parse('$baseUrl/$model:generateContent'),
                headers: {
                  'x-goog-api-key': apiKey,
                  'content-type': 'application/json',
                },
                body: encoded,
              )
              .timeout(callTimeout);
        } on TimeoutException {
          lastReason = 'AI phản hồi quá chậm';
          await _backoff(attempt);
          continue; // thử lại cùng model
        } on SocketException {
          lastReason = 'không kết nối được mạng';
          await _backoff(attempt);
          continue;
        } on http.ClientException {
          lastReason = 'lỗi kết nối mạng';
          await _backoff(attempt);
          continue;
        }

        final code = res.statusCode;
        if (code == 200) {
          if (parseJson != null) {
            try {
              final j = jsonDecode(utf8.decode(res.bodyBytes));
              return _Parsed(
                  parseJson(Map<String, dynamic>.from(j as Map)), model);
            } catch (_) {
              lastReason = 'AI trả về dữ liệu không đúng định dạng';
              break;
            }
          }
          final text = _extractText(res.bodyBytes);
          if (text != null) {
            try {
              return _Parsed(parse!(text), model);
            } catch (_) {
              lastReason = 'AI trả về dữ liệu không đúng định dạng';
              break; // model này trả rác: sang model kế
            }
          }
          lastReason = 'AI không trả về nội dung';
          break;
        }
        if (code == 400 || code == 401 || code == 403) {
          throw GeminiException(
              GeminiErrorKind.invalidKey,
              'API key không đúng hoặc không có quyền dùng AI '
              '(mã $code). Hãy kiểm tra lại key trong Cài đặt > Trợ lý AI.');
        }
        if (code == 429) {
          lastReason = 'đã hết hạn mức dùng AI miễn phí';
          break; // chờ vài giây không giúp ích: sang model kế
        }
        if (code == 404) {
          lastReason = 'model "$model" không còn khả dụng';
          break;
        }
        // 503, 500, 502, 504, ...: thử lại, rồi sang model kế
        lastReason = 'dịch vụ AI đang quá tải (mã $code)';
        await _backoff(attempt);
      }
    }
    throw _temporary(lastReason, retryHint);
  }

  Future<void> _backoff(int attempt) async {
    if (attempt + 1 < attemptsPerModel) await _delay(retryDelay);
  }

  GeminiException _temporary(String reason, String hint) => GeminiException(
      GeminiErrorKind.temporary, 'AI tạm thời chưa phản hồi ($reason). $hint');

  static String? _extractText(List<int> bodyBytes) {
    try {
      final j = jsonDecode(utf8.decode(bodyBytes));
      final parts = j['candidates'][0]['content']['parts'] as List;
      final text = parts.map((p) => p['text'] ?? '').join();
      return text.isEmpty ? null : text;
    } catch (_) {
      return null;
    }
  }

  void close() => _http.close();
}

class _Parsed<T> {
  final T value;
  final String model;
  _Parsed(this.value, this.model);
}
