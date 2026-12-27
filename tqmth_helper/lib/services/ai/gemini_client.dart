import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'ai_client.dart';

const String kDefaultGeminiModel = 'gemini-flash-lite-latest';
const List<String> kSupportedGeminiModels = [
  'gemini-flash-lite-latest',
  'gemini-2.5-flash',
];

final _modelPattern = RegExp(r'^[A-Za-z0-9._-]{1,64}$');

bool isValidModelName(String model) => _modelPattern.hasMatch(model);

/// Gọi Gemini Free qua REST. Khóa API đi trong header `x-goog-api-key`, không đặt trong URL,
/// không ghi log khóa hay dữ liệu nhạy cảm.
class GeminiClient implements AiClient {
  final String apiKey;
  final String model;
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

  Future<List<Map<String, dynamic>>> _generate(
      Map<String, dynamic> body) async {
    if (!isValidModelName(model)) {
      throw const AiException(
          AiErrorCode.badResponse, 'Tên model AI không hợp lệ.');
    }
    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$model:generateContent',
    );
    final client = _http ?? http.Client();
    final http.Response res;
    try {
      res = await client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey,
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const AiException(
        AiErrorCode.timeout,
        'AI phản hồi quá lâu (hơn 30 giây). Vui lòng thử lại.',
      );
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
        AiErrorCode.network,
        'Không kết nối được tới Gemini. Hãy kiểm tra mạng và thử lại.',
      );

  static AiException mapHttpError(int status, String body) {
    final lower = body.toLowerCase();
    final keyProblem =
        lower.contains('api_key_invalid') || lower.contains('api key');
    if (status == 401 || status == 403 || (status == 400 && keyProblem)) {
      return const AiException(
        AiErrorCode.invalidKey,
        'Khóa API không đúng hoặc không có quyền. Hãy kiểm tra lại khóa trong Cài đặt AI.',
      );
    }
    if (status == 429) {
      return const AiException(
        AiErrorCode.quota,
        'Bản Gemini Free đang hết hạn mức phút (429). Vui lòng đợi khoảng 60 giây rồi thử lại.',
      );
    }
    if (status >= 500) {
      return const AiException(
        AiErrorCode.badResponse,
        'Dịch vụ Gemini đang gặp sự cố tạm thời. Vui lòng thử lại sau.',
      );
    }
    return const AiException(
      AiErrorCode.badResponse,
      'AI không xử lý được yêu cầu này. Hãy kiểm tra tên model hoặc ảnh đầu vào.',
    );
  }

  static List<Map<String, dynamic>> _extractParts(String body) {
    const bad =
        AiException(AiErrorCode.badResponse, 'AI trả về kết quả không hợp lệ.');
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
          AiErrorCode.badResponse,
          'AI từ chối xử lý nội dung này. Hãy thử ảnh rõ nét hơn.',
        );
      }
      throw bad;
    }
    final content = (candidates.first as Map)['content'];
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List || parts.isEmpty) throw bad;
    return [
      for (final p in parts)
        if (p is Map) Map<String, dynamic>.from(p),
    ];
  }
}

/// Đọc một đối tượng JSON từ chuỗi AI trả về (chấp nhận bọc trong ```json ... ```).
Map<String, dynamic> parseJsonObject(String text) {
  const bad =
      AiException(AiErrorCode.badResponse, 'AI trả về JSON không đọc được.');
  var s = text.trim();
  if (s.startsWith('```')) {
    s = s
        .replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '')
        .replaceFirst(RegExp(r'```\s*$'), '')
        .trim();
  }
  try {
    final v = jsonDecode(s);
    if (v is Map) return Map<String, dynamic>.from(v);
  } on FormatException {
    throw bad;
  }
  throw bad;
}
