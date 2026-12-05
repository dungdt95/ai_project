import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Lỗi AI có thông điệp tiếng Việt, hiển thị thẳng cho người dùng.
class AiException implements Exception {
  const AiException(this.message, {this.statusCode});

  final String message;

  /// Mã HTTP của Gemini (nếu có) để màn gọi tuỳ biến thông điệp.
  final int? statusCode;

  @override
  String toString() => message;
}

/// Người dùng bấm Huỷ khi đang chờ AI.
class AiCancelledException extends AiException {
  const AiCancelledException() : super('Đã huỷ.');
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
    if (CancelToken.isCancel(error)) return const AiCancelledException();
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
        statusCode: 429,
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
  if (error is FormatException) {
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

/// Nguồn web trong `groundingMetadata.groundingChunks[].web`.
class GroundingSource {
  const GroundingSource({required this.uri, required this.title});

  final String uri;
  final String title;
}

/// Phản hồi text kèm nguồn tham khảo (khi bật công cụ tìm kiếm).
class AiTextResult {
  const AiTextResult(this.text, [this.sources = const []]);

  final String text;
  final List<GroundingSource> sources;
}

/// Công cụ tìm kiếm Google cho Gemini (grounding).
const Map<String, Object?> googleSearchTool = {
  'google_search': <String, Object?>{},
};

/// REST client Gemini qua Dio. API key gửi bằng header `x-goog-api-key`,
/// KHÔNG đặt trong URL/query và không bao giờ được log.
class GeminiClient {
  /// [retryDelay] là khoảng chờ trước lần thử lại duy nhất khi gặp 503;
  /// [delay] cho phép test thay bằng bản không chờ thật.
  GeminiClient(
    this._dio, {
    this.retryDelay = const Duration(seconds: 3),
    Future<void> Function(Duration)? delay,
  }) : _delay = delay ?? Future<void>.delayed;

  static const String baseUrl = 'https://generativelanguage.googleapis.com';
  static const String keyHeader = 'x-goog-api-key';
  static final RegExp _modelPattern = RegExp(r'^[A-Za-z0-9._-]+$');

  static const Set<String> _blockedFinishReasons = {
    'SAFETY',
    'PROHIBITED_CONTENT',
    'BLOCKLIST',
    'SPII',
  };

  final Dio _dio;
  final Duration retryDelay;
  final Future<void> Function(Duration) _delay;

  static Dio createDio() => Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 180),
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
    double temperature = 0.2,
    CancelToken? cancelToken,
  }) async {
    final body = _body(
      prompt: prompt,
      systemInstruction: systemInstruction,
      images: images,
      generationConfig: {
        'responseMimeType': 'application/json',
        'responseSchema': schema,
        'temperature': temperature,
      },
    );
    const attempts = 2; // lần đầu + đúng 1 lần thử lại
    for (var i = 0; i < attempts; i++) {
      try {
        final text = await _generate(apiKey, model, body, cancelToken);
        return parse(decodeAiJson(text));
      } on FormatException {
        // thử lại
      }
    }
    throw const AiException(
      'AI trả về dữ liệu chưa đúng định dạng. Hãy thử lại.',
    );
  }

  /// Tác vụ trả text thường (hỏi đáp).
  Future<String> generateText({
    required String apiKey,
    required String model,
    required String prompt,
    String? systemInstruction,
    List<AiImage> images = const [],
    double temperature = 0.2,
    CancelToken? cancelToken,
  }) async => (await generateTextResult(
    apiKey: apiKey,
    model: model,
    prompt: prompt,
    systemInstruction: systemInstruction,
    images: images,
    temperature: temperature,
    cancelToken: cancelToken,
  )).text;

  /// Như [generateText] nhưng trả thêm nguồn tham khảo; [tools] (vd. [googleSearchTool])
  /// được gửi nguyên vào body. Không dùng cùng `responseSchema`.
  Future<AiTextResult> generateTextResult({
    required String apiKey,
    required String model,
    required String prompt,
    String? systemInstruction,
    List<AiImage> images = const [],
    double temperature = 0.2,
    List<Map<String, Object?>> tools = const [],
    CancelToken? cancelToken,
  }) async {
    final body = _body(
      prompt: prompt,
      systemInstruction: systemInstruction,
      images: images,
      generationConfig: {'temperature': temperature},
      tools: tools,
    );
    try {
      final r = await _generateResult(apiKey, model, body, cancelToken);
      return AiTextResult(r.text.trim(), r.sources);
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
    List<Map<String, Object?>> tools = const [],
  }) => {
    if (tools.isNotEmpty) 'tools': tools,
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
        ],
      },
    ],
    'generationConfig': generationConfig,
  };

  Future<String> _generate(
    String apiKey,
    String model,
    Map<String, Object?> body, [
    CancelToken? cancelToken,
  ]) async => (await _generateResult(apiKey, model, body, cancelToken)).text;

  Future<AiTextResult> _generateResult(
    String apiKey,
    String model,
    Map<String, Object?> body, [
    CancelToken? cancelToken,
  ]) async {
    _requireKey(apiKey);
    final id = model.trim();
    if (!_modelPattern.hasMatch(id)) {
      throw const AiException('Tên model AI không hợp lệ. Hãy chọn lại model.');
    }
    // 503 (máy chủ bận) thử lại đúng 1 lần; độc lập với retry JSON hỏng ở generateStructured.
    for (var attempt = 0; ; attempt++) {
      try {
        final res = await _dio.post<Object?>(
          '/v1beta/models/$id:generateContent',
          data: body,
          cancelToken: cancelToken,
          options: Options(
            headers: {keyHeader: apiKey.trim()},
            contentType: Headers.jsonContentType,
          ),
        );
        return AiTextResult(_extractText(res.data), _extractSources(res.data));
      } on DioException catch (e) {
        if (attempt == 0 && e.response?.statusCode == 503) {
          await _delay(retryDelay);
          if (cancelToken?.isCancelled ?? false) {
            throw const AiCancelledException();
          }
          continue;
        }
        throw friendlyAiError(e);
      } on SocketException catch (e) {
        throw friendlyAiError(e);
      } on TimeoutException catch (e) {
        throw friendlyAiError(e);
      }
    }
  }

  /// Nguồn từ `groundingMetadata.groundingChunks[].web`; chỉ nhận http/https.
  List<GroundingSource> _extractSources(Object? data) {
    if (data is! Map) return const [];
    final candidates = data['candidates'];
    final first = candidates is List && candidates.isNotEmpty
        ? candidates.first
        : null;
    final meta = first is Map ? first['groundingMetadata'] : null;
    final chunks = meta is Map ? meta['groundingChunks'] : null;
    if (chunks is! List) return const [];
    final out = <GroundingSource>[];
    for (final c in chunks) {
      final web = c is Map ? c['web'] : null;
      if (web is! Map) continue;
      final uri = web['uri'];
      if (uri is! String) continue;
      final parsed = Uri.tryParse(uri.trim());
      if (parsed == null ||
          (parsed.scheme != 'https' && parsed.scheme != 'http') ||
          parsed.host.isEmpty ||
          out.any((s) => s.uri == uri.trim())) {
        continue;
      }
      final title = web['title'];
      out.add(
        GroundingSource(
          uri: uri.trim(),
          title: title is String && title.trim().isNotEmpty
              ? title.trim()
              : parsed.host,
        ),
      );
    }
    return out;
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
    final finish = first is Map ? first['finishReason'] : null;
    if (finish is String && _blockedFinishReasons.contains(finish)) {
      throw const AiException(
        'AI từ chối phân tích nội dung này. Hãy thử ảnh hoặc thông tin khác.',
      );
    }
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
