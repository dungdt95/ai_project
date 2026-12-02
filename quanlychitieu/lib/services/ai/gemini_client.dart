import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'ai_client.dart';

const kDefaultGeminiModel = 'gemini-flash-lite-latest';

final _modelPattern = RegExp(r'^[A-Za-z0-9._-]{1,64}$');

bool isValidModelName(String model) => _modelPattern.hasMatch(model);

/// Gọi Gemini qua REST. Khóa API đi trong header, không có trong URL; không ghi log khóa,
/// câu hỏi hay nội dung trả về.
class GeminiClient implements AiClient {
  final String apiKey;
  final String model;
  /// Client do bên ngoài truyền vào (test) thì bên ngoài tự đóng; null → mỗi request tạo một
  /// client riêng và đóng ngay sau khi xong để không giữ kết nối thừa.
  final http.Client? _http;
  final Duration timeout;

  GeminiClient({
    required this.apiKey,
    this.model = kDefaultGeminiModel,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 30),
  }) : _http = httpClient;

  @override
  Future<Map<String, dynamic>> generateJson(
    String prompt,
    Map<String, dynamic> schema, {
    Uint8List? imageBytes,
    String? mimeType,
  }) async {
    final body = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt},
            if (imageBytes != null)
              {
                'inlineData': {
                  'mimeType': mimeType ?? 'image/jpeg',
                  'data': base64Encode(imageBytes),
                },
              },
          ],
        },
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'responseSchema': schema,
        'temperature': 0.1,
      },
    };
    final parts = await _generate(body);
    final text = parts.map((p) => p['text']).whereType<String>().join();
    return parseJsonObject(text);
  }

  @override
  Future<AiChatReply> chat(
    List<AiMessage> history, {
    String? systemInstruction,
    List<AiToolDeclaration> tools = const [],
  }) async {
    final body = {
      'contents': [for (final m in history) _encodeMessage(m)],
      if (systemInstruction != null)
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction},
          ],
        },
      if (tools.isNotEmpty)
        'tools': [
          {
            'functionDeclarations': [
              for (final t in tools)
                {'name': t.name, 'description': t.description, 'parameters': t.parameters},
            ],
          },
        ],
      'generationConfig': {'temperature': 0.3},
    };
    final parts = await _generate(body);
    final calls = <AiToolCall>[];
    final text = StringBuffer();
    for (final p in parts) {
      final fc = p['functionCall'];
      if (fc is Map) {
        final args = fc['args'];
        calls.add(AiToolCall(
          fc['name'] as String? ?? '',
          args is Map ? Map<String, dynamic>.from(args) : <String, dynamic>{},
        ));
      } else if (p['text'] is String && p['thought'] != true) {
        text.write(p['text']);
      }
    }
    return AiChatReply(text: text.isEmpty ? null : text.toString(), calls: calls, raw: parts);
  }

  Map<String, dynamic> _encodeMessage(AiMessage m) {
    switch (m.role) {
      case 'user':
        return {
          'role': 'user',
          'parts': [
            {'text': m.text ?? ''},
          ],
        };
      case 'model':
        final raw = m.raw;
        if (raw is List && raw.isNotEmpty) return {'role': 'model', 'parts': raw};
        return {
          'role': 'model',
          'parts': [
            if (m.text != null) {'text': m.text},
            for (final c in m.calls) {'functionCall': {'name': c.name, 'args': c.args}},
          ],
        };
      default:
        return {
          'role': 'user',
          'parts': [
            for (final r in m.results)
              {'functionResponse': {'name': r.name, 'response': r.response}},
          ],
        };
    }
  }

  Future<List<Map<String, dynamic>>> _generate(Map<String, dynamic> body) async {
    if (!isValidModelName(model)) {
      throw const AiException(AiErrorCode.badResponse, 'Tên model AI không hợp lệ.');
    }
    final uri =
        Uri.https('generativelanguage.googleapis.com', '/v1beta/models/$model:generateContent');
    final client = _http ?? http.Client();
    final http.Response res;
    try {
      res = await client
          .post(
            uri,
            headers: {'Content-Type': 'application/json', 'x-goog-api-key': apiKey},
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const AiException(
          AiErrorCode.timeout, 'AI phản hồi quá lâu (hơn 30 giây). Vui lòng thử lại.');
    } on SocketException {
      throw _networkError();
    } on http.ClientException {
      throw _networkError();
    } finally {
      if (_http == null) client.close();
    }
    final text = utf8.decode(res.bodyBytes, allowMalformed: true);
    if (res.statusCode != 200) throw mapHttpError(res.statusCode, text);
    return _extractParts(text);
  }

  static AiException _networkError() => const AiException(
      AiErrorCode.network, 'Không kết nối được tới AI. Hãy kiểm tra mạng và thử lại.');

  /// Đổi mã lỗi HTTP sang [AiException]. 400 chỉ coi là sai khóa khi nội dung nhắc tới khóa API
  /// (400 còn xảy ra vì yêu cầu sai định dạng).
  static AiException mapHttpError(int status, String body) {
    final lower = body.toLowerCase();
    final keyProblem = lower.contains('api_key_invalid') || lower.contains('api key');
    if (status == 401 || status == 403 || (status == 400 && keyProblem)) {
      return const AiException(AiErrorCode.invalidKey,
          'Khóa API không đúng hoặc không có quyền. Hãy kiểm tra lại khóa trong Cài đặt > Trợ lý AI.');
    }
    if (status == 429) {
      return const AiException(AiErrorCode.quota,
          'Đã hết hạn mức sử dụng AI (quota) hoặc gửi quá nhanh. Hãy thử lại sau.');
    }
    if (status >= 500) {
      return const AiException(
          AiErrorCode.badResponse, 'Dịch vụ AI đang gặp sự cố. Vui lòng thử lại sau.');
    }
    return const AiException(AiErrorCode.badResponse,
        'AI không xử lý được yêu cầu này. Hãy kiểm tra tên model rồi thử lại.');
  }

  static List<Map<String, dynamic>> _extractParts(String body) {
    const bad = AiException(AiErrorCode.badResponse, 'AI trả về kết quả không hợp lệ.');
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw bad;
    }
    if (decoded is! Map) throw bad;
    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty || candidates.first is! Map) {
      if (decoded['promptFeedback'] is Map) {
        throw const AiException(
            AiErrorCode.badResponse, 'AI từ chối xử lý nội dung này. Hãy thử cách diễn đạt khác.');
      }
      throw bad;
    }
    final content = (candidates.first as Map)['content'];
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List || parts.isEmpty) throw bad;
    return [for (final p in parts) if (p is Map) Map<String, dynamic>.from(p)];
  }
}

/// Đọc một đối tượng JSON từ chuỗi AI trả về (chấp nhận bọc trong ```json ... ```).
Map<String, dynamic> parseJsonObject(String text) {
  const bad = AiException(AiErrorCode.badResponse, 'AI trả về kết quả không đọc được.');
  var s = text.trim();
  if (s.startsWith('```')) {
    s = s.replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '').replaceFirst(RegExp(r'```\s*$'), '').trim();
  }
  try {
    final v = jsonDecode(s);
    if (v is Map) return Map<String, dynamic>.from(v);
  } on FormatException {
    throw bad;
  }
  throw bad;
}
