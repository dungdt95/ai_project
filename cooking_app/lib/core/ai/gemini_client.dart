import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../models/recipe_format_exception.dart';

/// Lỗi AI có thông điệp tiếng Việt, hiển thị thẳng cho người dùng.
class AiException implements Exception {
  const AiException(this.message, {this.statusCode});

  final String message;

  /// Mã HTTP của Gemini (nếu có) để màn gọi tuỳ biến thông điệp, ví dụ video YouTube riêng tư.
  final int? statusCode;

  @override
  String toString() => message;
}

/// Không có API key: UI dùng loại này để hiện hướng dẫn nhập key.
class MissingApiKeyException extends AiException {
  const MissingApiKeyException()
    : super('Chưa có Gemini API Key. Hãy nhập key trong Cài đặt AI.');
}

/// Bóc JSON từ phản hồi text của LLM (bỏ rào markdown ```json nếu có).
Object? decodeAiJson(String rawText) {
  var text = rawText.trim();
  final fence = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$').firstMatch(text);
  if (fence != null) text = (fence.group(1) ?? '').trim();
  return jsonDecode(text);
}

/// Đổi lỗi Dio / mạng thành thông điệp tiếng Việt thân thiện.
AiException friendlyAiError(Object error) {
  if (error is AiException) return error;
  if (error is SocketException || error is HttpException) {
    return const AiException(
      'Không có kết nối mạng. Hãy kiểm tra Internet rồi thử lại.',
    );
  }
  if (error is TimeoutException) {
    return const AiException('AI phản hồi quá chậm. Hãy thử lại sau.');
  }
  if (error is DioException) {
    final code = error.response?.statusCode;
    if (code == 400 || code == 401 || code == 403) {
      return AiException(
        'Gemini API Key không hợp lệ hoặc không có quyền dùng model này. '
        'Hãy kiểm tra lại trong Cài đặt AI.',
        statusCode: code,
      );
    }
    if (code == 404) {
      return const AiException(
        'Model AI không tồn tại. Hãy tải lại danh sách model trong Cài đặt AI.',
      );
    }
    if (code == 429) {
      return const AiException(
        'Key tạm hết hạn mức (429). Hãy đợi khoảng 1 phút rồi thử lại.',
      );
    }
    if (code != null && code >= 500) {
      return AiException(
        'Máy chủ Gemini đang bận ($code). Hãy thử lại sau ít phút.',
      );
    }
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const AiException('AI phản hồi quá chậm. Hãy thử lại sau.');
      case DioExceptionType.connectionError:
        return const AiException(
          'Không có kết nối mạng. Hãy kiểm tra Internet rồi thử lại.',
        );
      default:
        return const AiException('Không kết nối được tới AI. Hãy thử lại sau.');
    }
  }
  if (error is FormatException || error is RecipeFormatException) {
    return const AiException(
      'AI trả về dữ liệu chưa đúng định dạng. Hãy thử lại.',
    );
  }
  return const AiException('Đã xảy ra lỗi khi gọi AI. Hãy thử lại.');
}

/// Ảnh đã nén gửi kèm prompt.
class AiImage {
  const AiImage(this.bytes, {this.mimeType = 'image/jpeg'});

  final Uint8List bytes;
  final String mimeType;
}

/// Tệp tham chiếu bằng URI gửi kèm prompt (video YouTube công khai: `file_data.file_uri`).
class AiFileUri {
  const AiFileUri(this.uri, {this.mimeType = 'video/*'});

  final String uri;
  final String mimeType;
}

/// REST client Gemini qua Dio. API key gửi bằng header `x-goog-api-key`,
/// KHÔNG đặt trong URL/query và không bao giờ được log.
class GeminiClient {
  GeminiClient(this._dio);

  static const String baseUrl = 'https://generativelanguage.googleapis.com';
  static const String keyHeader = 'x-goog-api-key';
  static final RegExp _modelPattern = RegExp(r'^[A-Za-z0-9._-]+$');

  final Dio _dio;

  static Dio createDio() => Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 90),
      sendTimeout: const Duration(seconds: 90),
    ),
  );

  /// Tác vụ trả JSON theo [schema]. JSON hỏng / không qua [parse] → thử lại đúng 1 lần.
  Future<T> generateStructured<T>({
    required String apiKey,
    required String model,
    required String prompt,
    required Map<String, Object?> schema,
    required T Function(Object? json) parse,
    String? systemInstruction,
    List<AiImage> images = const [],
    List<AiFileUri> fileUris = const [],
    double temperature = 0.4,
  }) async {
    final body = _body(
      prompt: prompt,
      systemInstruction: systemInstruction,
      images: images,
      fileUris: fileUris,
      generationConfig: {
        'responseMimeType': 'application/json',
        'responseSchema': schema,
        'temperature': temperature,
      },
    );
    const attempts = 2; // lần đầu + đúng 1 lần thử lại
    for (var i = 0; i < attempts; i++) {
      try {
        final text = await _generate(apiKey, model, body);
        return parse(decodeAiJson(text));
      } on FormatException {
        // thử lại
      } on RecipeFormatException {
        // thử lại
      }
    }
    throw const AiException(
      'AI trả về dữ liệu chưa đúng định dạng. Hãy thử lại.',
    );
  }

  /// Tác vụ trả text thường (SOS).
  Future<String> generateText({
    required String apiKey,
    required String model,
    required String prompt,
    String? systemInstruction,
    List<AiImage> images = const [],
    double temperature = 0.5,
  }) async {
    final body = _body(
      prompt: prompt,
      systemInstruction: systemInstruction,
      images: images,
      generationConfig: {'temperature': temperature},
    );
    try {
      return (await _generate(apiKey, model, body)).trim();
    } on FormatException {
      throw const AiException('AI chưa trả lời được. Hãy thử hỏi lại.');
    }
  }

  /// Danh sách model hỗ trợ generateContent (đã bỏ tiền tố `models/`).
  Future<List<String>> listModels({required String apiKey}) async {
    _requireKey(apiKey);
    try {
      final res = await _dio.get<Object?>(
        '/v1beta/models',
        queryParameters: {'pageSize': 200},
        options: Options(headers: {keyHeader: apiKey.trim()}),
      );
      final data = res.data;
      final models = data is Map ? data['models'] : null;
      if (models is! List) return const [];
      final out = <String>[];
      for (final m in models) {
        if (m is! Map) continue;
        final name = m['name'];
        final methods = m['supportedGenerationMethods'];
        if (name is! String) continue;
        if (methods is List && !methods.contains('generateContent')) continue;
        final id = name.startsWith('models/') ? name.substring(7) : name;
        if (id.startsWith('gemini') && !out.contains(id)) out.add(id);
      }
      out.sort();
      return out;
    } on Object catch (e) {
      throw friendlyAiError(e);
    }
  }

  // ---- nội bộ ----

  void _requireKey(String apiKey) {
    if (apiKey.trim().isEmpty) throw const MissingApiKeyException();
  }

  Map<String, Object?> _body({
    required String prompt,
    required Map<String, Object?> generationConfig,
    String? systemInstruction,
    List<AiImage> images = const [],
    List<AiFileUri> fileUris = const [],
  }) => {
    if (systemInstruction != null && systemInstruction.isNotEmpty)
      'systemInstruction': {
        'parts': [
          {'text': systemInstruction},
        ],
      },
    'contents': [
      {
        'role': 'user',
        'parts': [
          {'text': prompt},
          for (final img in images)
            {
              'inline_data': {
                'mime_type': img.mimeType,
                'data': base64Encode(img.bytes),
              },
            },
          for (final f in fileUris)
            {
              'file_data': {'mime_type': f.mimeType, 'file_uri': f.uri},
            },
        ],
      },
    ],
    'generationConfig': generationConfig,
  };

  Future<String> _generate(
    String apiKey,
    String model,
    Map<String, Object?> body,
  ) async {
    _requireKey(apiKey);
    final id = model.trim();
    if (!_modelPattern.hasMatch(id)) {
      throw const AiException('Tên model AI không hợp lệ. Hãy chọn lại model.');
    }
    try {
      final res = await _dio.post<Object?>(
        '/v1beta/models/$id:generateContent',
        data: body,
        options: Options(
          headers: {keyHeader: apiKey.trim()},
          contentType: Headers.jsonContentType,
        ),
      );
      return _extractText(res.data);
    } on DioException catch (e) {
      throw friendlyAiError(e);
    } on SocketException catch (e) {
      throw friendlyAiError(e);
    } on TimeoutException catch (e) {
      throw friendlyAiError(e);
    }
  }

  String _extractText(Object? data) {
    if (data is! Map) throw const FormatException('Phản hồi không hợp lệ');
    final feedback = data['promptFeedback'];
    if (feedback is Map && feedback['blockReason'] != null) {
      throw const AiException(
        'AI từ chối xử lý nội dung này. Hãy thử câu hỏi hoặc ảnh khác.',
      );
    }
    final candidates = data['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const FormatException('Không có kết quả');
    }
    final first = candidates.first;
    final content = first is Map ? first['content'] : null;
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List) throw const FormatException('Không có nội dung');
    final text = parts
        .whereType<Map>()
        .map((p) => p['text'])
        .whereType<String>()
        .join();
    if (text.trim().isEmpty) throw const FormatException('Nội dung rỗng');
    return text;
  }
}
