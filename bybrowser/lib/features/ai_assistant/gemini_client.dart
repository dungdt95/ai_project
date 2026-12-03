import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Lỗi có thông điệp thân thiện tiếng Việt khi gọi Gemini API.
class GeminiException implements Exception {
  const GeminiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class GeminiMessage {
  const GeminiMessage({required this.role, required this.text});

  /// `'user'` hoặc `'model'`.
  final String role;
  final String text;
}

/// Client gọi trực tiếp Gemini REST API v1beta qua `http`, hỗ trợ streaming SSE
/// và gửi PDF inline (multimodal) cho tài liệu PDF scan.
class GeminiClient {
  GeminiClient({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  static const _baseUrl = 'https://generativelanguage.googleapis.com/v1beta';

  final http.Client _http;

  /// Gửi hội thoại kèm ngữ cảnh tài liệu và stream từng đoạn văn bản trả về.
  Stream<String> streamGenerateContent({
    required String apiKey,
    required String model,
    required List<GeminiMessage> history,
    String? systemInstruction,
    Uint8List? inlinePdfBytes,
  }) async* {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      throw const GeminiException('Chưa cấu hình Gemini API Key.');
    }
    final cleanModel = model.trim();
    final uri = Uri.parse(
      '$_baseUrl/models/$cleanModel:streamGenerateContent?alt=sse',
    );

    final contents = <Map<String, Object?>>[];
    for (var i = 0; i < history.length; i++) {
      final msg = history[i];
      final parts = <Map<String, Object?>>[];
      // Đính kèm PDF inline vào lượt user đầu tiên nếu có.
      if (i == 0 && msg.role == 'user' && inlinePdfBytes != null) {
        parts.add({
          'inlineData': {
            'mimeType': 'application/pdf',
            'data': base64Encode(inlinePdfBytes),
          },
        });
      }
      parts.add({'text': msg.text});
      contents.add({'role': msg.role, 'parts': parts});
    }

    final body = <String, Object?>{
      'contents': contents,
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction.trim()},
          ],
        },
    };

    final req = http.Request('POST', uri)
      ..headers['Content-Type'] = 'application/json'
      ..headers['x-goog-api-key'] = cleanKey
      ..body = jsonEncode(body);

    final http.StreamedResponse resp;
    try {
      resp = await _http.send(req).timeout(const Duration(seconds: 45));
    } on SocketException {
      throw const GeminiException(
        'Không có kết nối mạng. Vui lòng bật Wi-Fi hoặc dữ liệu di động.',
      );
    } on TimeoutException {
      throw const GeminiException(
        'Kết nối tới Gemini API bị quá thời gian. Vui lòng thử lại.',
      );
    } on http.ClientException catch (e) {
      throw GeminiException('Lỗi kết nối mạng: ${e.message}');
    }

    if (resp.statusCode != 200) {
      final errBody = await resp.stream.bytesToString();
      throw _mapHttpError(resp.statusCode, errBody);
    }

    // Đọc luồng SSE từng dòng (`data: {...}`).
    final lines = resp.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final line in lines) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('data:')) continue;
      final payload = trimmed.substring(5).trim();
      if (payload.isEmpty || payload == '[DONE]') continue;
      final Map<String, dynamic> decoded;
      try {
        decoded = jsonDecode(payload) as Map<String, dynamic>;
      } catch (_) {
        continue;
      }
      final candidates = decoded['candidates'];
      if (candidates is! List || candidates.isEmpty) continue;
      final content = (candidates.first as Map<String, dynamic>)['content'];
      if (content is! Map<String, dynamic>) continue;
      final parts = content['parts'];
      if (parts is! List) continue;
      for (final p in parts) {
        if (p is Map<String, dynamic>) {
          final text = p['text'];
          if (text is String && text.isNotEmpty) {
            yield text;
          }
        }
      }
    }
  }

  /// Kiểm tra API Key và model có hoạt động không.
  Future<void> testConnection({
    required String apiKey,
    required String model,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      throw const GeminiException('Vui lòng nhập Gemini API Key.');
    }
    final uri = Uri.parse('$_baseUrl/models/${model.trim()}:generateContent');
    final http.Response resp;
    try {
      resp = await _http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': cleanKey,
            },
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': 'Xin chào'},
                  ],
                },
              ],
              'generationConfig': {'maxOutputTokens': 8},
            }),
          )
          .timeout(const Duration(seconds: 20));
    } on SocketException {
      throw const GeminiException(
        'Không có kết nối mạng. Vui lòng kiểm tra Wi-Fi hoặc 4G/5G.',
      );
    } on TimeoutException {
      throw const GeminiException('Hết thời gian chờ phản hồi từ Gemini API.');
    } on http.ClientException catch (e) {
      throw GeminiException('Lỗi kết nối mạng: ${e.message}');
    }

    if (resp.statusCode != 200) {
      throw _mapHttpError(resp.statusCode, resp.body);
    }
  }

  static GeminiException _mapHttpError(int statusCode, String body) {
    String? apiMsg;
    try {
      final parsed = jsonDecode(body);
      if (parsed is Map<String, dynamic>) {
        final err = parsed['error'];
        if (err is Map<String, dynamic> && err['message'] is String) {
          apiMsg = err['message'] as String;
        }
      }
    } catch (_) {}

    final lower = (apiMsg ?? body).toLowerCase();
    if (statusCode == 401 || statusCode == 403) {
      return GeminiException(
        'API Key không hợp lệ hoặc không có quyền truy cập model này.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 400) {
      if (lower.contains('api key') || lower.contains('api_key')) {
        return const GeminiException(
          'API Key không hợp lệ. Vui lòng kiểm tra lại trong Cài đặt AI.',
          statusCode: 400,
        );
      }
      if (lower.contains('token') ||
          lower.contains('too large') ||
          lower.contains('exceeds')) {
        return const GeminiException(
          'Nội dung tài liệu vượt quá giới hạn ngữ cảnh của model.',
          statusCode: 400,
        );
      }
      return GeminiException(
        apiMsg ?? 'Yêu cầu không hợp lệ (400).',
        statusCode: 400,
      );
    }
    if (statusCode == 404) {
      return const GeminiException(
        'Không tìm thấy model đã cấu hình. Hãy kiểm tra lại tên model.',
        statusCode: 404,
      );
    }
    if (statusCode == 429) {
      return const GeminiException(
        'Đã vượt giới hạn lượt gọi (quota 429). Vui lòng đợi một lát rồi thử lại.',
        statusCode: 429,
      );
    }
    return GeminiException(
      apiMsg ?? 'Lỗi máy chủ Gemini ($statusCode).',
      statusCode: statusCode,
    );
  }

  void close() => _http.close();
}
