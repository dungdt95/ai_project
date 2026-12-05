import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'ai_settings.dart';

/// Lỗi có thông điệp tiếng Việt rõ ràng khi gọi Gemini API.
class AiException implements Exception {
  const AiException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Bóc JSON sạch từ phản hồi text của LLM (bỏ markdown ```json ... ``` nếu có).
dynamic decodeAiJson(String rawText) {
  var text = rawText.trim();
  final fence = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$').firstMatch(text);
  if (fence != null) {
    text = fence.group(1)!.trim();
  }
  return jsonDecode(text);
}

/// Đổi lỗi Dio / mạng / Gemini API sang thông điệp tiếng Việt ngắn gọn.
String friendlyAiError(Object error) {
  if (error is AiException) return error.message;
  if (error is SocketException || error is HttpException) {
    return 'Không có kết nối mạng. Vui lòng kiểm tra Internet và thử lại.';
  }
  if (error is TimeoutException) {
    return 'Gemini phản hồi quá chậm. Vui lòng thử lại sau.';
  }
  if (error is DioException) {
    final code = error.response?.statusCode;
    if (code == 400 || code == 401 || code == 403) {
      return 'Gemini API Key không hợp lệ hoặc không có quyền truy cập model này.';
    }
    if (code == 429) {
      return 'API Key tạm hết hạn mức miễn phí (429). Vui lòng đợi 1 phút rồi thử lại.';
    }
    if (code == 500 || code == 502 || code == 503 || code == 504) {
      return 'Máy chủ Gemini đang tạm quá tải ($code). Vui lòng thử lại sau ít phút.';
    }
    if (code == 404) {
      return 'Model AI không tồn tại. Hãy bấm ↻ trong Cài đặt AI để tải danh sách model.';
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return 'Kết nối tới Gemini bị quá thời gian. Vui lòng thử lại.';
    }
    return 'Lỗi kết nối AI: ${error.message ?? error.type.name}';
  }
  if (error is FormatException) {
    return 'AI trả về định dạng không hợp lệ. Vui lòng thử lại.';
  }
  return 'Đã xảy ra lỗi AI: $error';
}

/// REST client gọi Gemini API bằng `Dio` có sẵn (không thêm SDK nặng).
class GeminiClient {
  GeminiClient({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: 'https://generativelanguage.googleapis.com',
              connectTimeout: const Duration(seconds: 25),
              receiveTimeout: const Duration(seconds: 120),
              sendTimeout: const Duration(seconds: 120),
            ));

  final Dio _dio;

  /// Gọi Gemini trả về JSON có cấu trúc.
  Future<dynamic> generateJson({
    required AiSettings settings,
    required String prompt,
    String? systemInstruction,
    double temperature = 0.2,
    Duration? timeout,
  }) async {
    _ensureKey(settings);
    final body = <String, dynamic>{
      if (systemInstruction != null && systemInstruction.isNotEmpty)
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction}
          ],
        },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt}
          ],
        }
      ],
      'generationConfig': {
        'temperature': temperature,
        'responseMimeType': 'application/json',
      },
    };

    final future = _postWithRetry(
      '/v1beta/models/${settings.model}:generateContent',
      apiKey: settings.apiKey.trim(),
      data: body,
    );
    final res = timeout != null ? await future.timeout(timeout) : await future;
    final text = _extractText(res.data);
    return decodeAiJson(text);
  }

  /// Upload file audio lên Gemini Files API, chạy prompt trả về raw text (JSON/LRC),
  /// rồi tự xoá file tạm.
  Future<String> generateRawWithAudio({
    required AiSettings settings,
    required String filePath,
    required String prompt,
    String? systemInstruction,
    void Function(String stage)? onStage,
  }) async {
    _ensureKey(settings);
    final file = File(filePath);
    if (!await file.exists()) {
      throw const AiException('Không tìm thấy file nhạc trên máy.');
    }
    final size = await file.length();
    if (size > 30 * 1024 * 1024) {
      throw const AiException('File nhạc quá lớn (> 30MB) để gửi lên AI.');
    }

    final mimeType = _audioMimeType(filePath);
    String? uploadedName;
    try {
      onStage?.call('Đang tải file nhạc lên Gemini AI...');
      final uploaded = await _uploadFile(
        apiKey: settings.apiKey.trim(),
        file: file,
        mimeType: mimeType,
        size: size,
      );
      uploadedName = uploaded.name;

      if (uploaded.state == 'PROCESSING') {
        onStage?.call('AI đang xử lý file âm thanh...');
        await _waitForActive(settings.apiKey.trim(), uploaded.name);
      }

      onStage?.call('AI đang nghe nhạc & căn chỉnh lời Karaoke...');
      final body = <String, dynamic>{
        if (systemInstruction != null && systemInstruction.isNotEmpty)
          'systemInstruction': {
            'parts': [
              {'text': systemInstruction}
            ],
          },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {
                'fileData': {
                  'mimeType': mimeType,
                  'fileUri': uploaded.uri,
                }
              },
              {'text': prompt},
            ],
          }
        ],
        'generationConfig': {
          'temperature': 0.1,
          'maxOutputTokens': 8192,
          'responseMimeType': 'application/json',
        },
      };

      final res = await _postWithRetry(
        '/v1beta/models/${settings.model}:generateContent',
        apiKey: settings.apiKey.trim(),
        data: body,
        onRetry: (attempt, code, waitSec) => onStage?.call(
            'Máy chủ Gemini tạm quá tải ($code), tự thử lại lần $attempt sau ${waitSec}s...'),
      );
      return _extractText(res.data);
    } finally {
      if (uploadedName != null) {
        unawaited(_deleteRemoteFile(settings.apiKey.trim(), uploadedName));
      }
    }
  }

  /// Upload file audio lên Gemini Files API, chạy prompt trả về JSON, rồi tự xoá file tạm.
  Future<dynamic> generateJsonWithAudio({
    required AiSettings settings,
    required String filePath,
    required String prompt,
    String? systemInstruction,
    void Function(String stage)? onStage,
  }) async {
    final text = await generateRawWithAudio(
      settings: settings,
      filePath: filePath,
      prompt: prompt,
      systemInstruction: systemInstruction,
      onStage: onStage,
    );
    return decodeAiJson(text);
  }

  /// Lấy danh sách model Gemini thật sự khả dụng cho [apiKey] từ `GET /v1beta/models`.
  Future<List<String>> listAvailableModels(String apiKey) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw const AiException('Vui lòng nhập Gemini API Key trước.');
    }
    final res = await _dio.get<Map<String, dynamic>>(
      '/v1beta/models',
      queryParameters: {'pageSize': 100},
      options: _auth(key),
    ).timeout(const Duration(seconds: 15));

    final rawModels = res.data?['models'];
    if (rawModels is! List) return const [];

    final models = <String>[];
    for (final item in rawModels) {
      if (item is! Map) continue;
      final name = item['name'];
      final methods = item['supportedGenerationMethods'];
      if (name is! String || methods is! List) continue;
      if (!methods.contains('generateContent')) continue;
      final id = name.startsWith('models/') ? name.substring(7) : name;
      final lower = id.toLowerCase();
      if (!lower.startsWith('gemini-')) continue;
      if (lower.contains('embedding') ||
          lower.contains('tts') ||
          lower.contains('image-generation') ||
          lower.contains('imagen')) {
        continue;
      }
      models.add(id);
    }
    // Ưu tiên model mới (số phiên bản lớn) và dòng flash/hydrogen lên đầu.
    models.sort((a, b) => b.compareTo(a));
    return models;
  }

  /// Kiểm tra nhanh API Key & model có hoạt động hay không.
  Future<void> testConnection(AiSettings settings) async {
    _ensureKey(settings);
    final res = await _dio.post<Map<String, dynamic>>(
      '/v1beta/models/${settings.model}:generateContent',
      options: _auth(settings.apiKey.trim()),
      data: {
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': 'Trả về JSON {"ok": true}'}
            ],
          }
        ],
        'generationConfig': {
          'maxOutputTokens': 20,
          'responseMimeType': 'application/json',
        },
      },
    ).timeout(const Duration(seconds: 15));
    _extractText(res.data);
  }

  /// Key gửi qua header (không đặt trong URL để khỏi lộ trong log/lỗi mạng).
  Options _auth(String apiKey, [Map<String, String>? extra]) => Options(
        headers: {'x-goog-api-key': apiKey, ...?extra},
      );

  void _ensureKey(AiSettings settings) {
    if (!settings.hasApiKey) {
      throw const AiException(
          'Chưa nhập Gemini API Key. Hãy vào Cài đặt → Trợ lý AI để nhập key miễn phí.');
    }
  }

  /// Tự động thử lại tối đa 3 lần (backoff 4s → 8s → 15s) khi Gemini trả 503/500/429.
  Future<Response<Map<String, dynamic>>> _postWithRetry(
    String path, {
    required String apiKey,
    required Object data,
    void Function(int attempt, int statusCode, int waitSec)? onRetry,
  }) async {
    const delays = [4, 8, 15];
    for (var attempt = 0; ; attempt++) {
      try {
        return await _dio.post<Map<String, dynamic>>(
          path,
          options: _auth(apiKey),
          data: data,
        );
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        final retryable = code == 503 || code == 500 || code == 502 || code == 504 || code == 429;
        if (!retryable || attempt >= delays.length) rethrow;
        final waitSec = delays[attempt];
        onRetry?.call(attempt + 1, code!, waitSec);
        await Future<void>.delayed(Duration(seconds: waitSec));
      }
    }
  }

  Future<({String name, String uri, String state})> _uploadFile({
    required String apiKey,
    required File file,
    required String mimeType,
    required int size,
  }) async {
    // 1. Khởi tạo phiên resumable upload
    final startRes = await _dio.post<dynamic>(
      '/upload/v1beta/files',
      options: _auth(apiKey, {
        'X-Goog-Upload-Protocol': 'resumable',
        'X-Goog-Upload-Command': 'start',
        'X-Goog-Upload-Header-Content-Length': size.toString(),
        'X-Goog-Upload-Header-Content-Type': mimeType,
        'Content-Type': 'application/json',
      }),
      data: {
        'file': {'display_name': p.basename(file.path)},
      },
    );

    final uploadUrl = startRes.headers.value('x-goog-upload-url');
    if (uploadUrl == null || uploadUrl.isEmpty) {
      throw const AiException('Không khởi tạo được phiên tải file lên Gemini.');
    }

    // 2. Gửi nội dung file theo stream
    final bytes = await file.readAsBytes();
    final finishRes = await _dio.post<Map<String, dynamic>>(
      uploadUrl,
      options: _auth(apiKey, {
        'Content-Length': bytes.length.toString(),
        'X-Goog-Upload-Offset': '0',
        'X-Goog-Upload-Command': 'upload, finalize',
        'Content-Type': mimeType,
      }),
      data: bytes,
    );

    final fileObj = finishRes.data?['file'];
    if (fileObj is! Map) {
      throw const AiException('Gemini không trả về thông tin file đã tải lên.');
    }
    final name = fileObj['name'] as String?;
    final uri = fileObj['uri'] as String?;
    final state = (fileObj['state'] as String?) ?? 'ACTIVE';
    if (name == null || uri == null) {
      throw const AiException('Thiếu URI file sau khi tải lên Gemini.');
    }
    return (name: name, uri: uri, state: state);
  }

  Future<void> _waitForActive(String apiKey, String fileName) async {
    for (var i = 0; i < 15; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final res = await _dio.get<Map<String, dynamic>>(
        '/v1beta/$fileName',
        options: _auth(apiKey),
      );
      final state = res.data?['state'] as String?;
      if (state == 'ACTIVE') return;
      if (state == 'FAILED') {
        throw const AiException('Gemini không xử lý được định dạng file nhạc này.');
      }
    }
    throw const AiException('Gemini xử lý file nhạc quá lâu.');
  }

  Future<void> _deleteRemoteFile(String apiKey, String fileName) async {
    try {
      await _dio.delete<dynamic>(
        '/v1beta/$fileName',
        options: _auth(apiKey),
      );
    } catch (e) {
      debugPrint('Xoá file tạm Gemini thất bại ($fileName): $e');
    }
  }

  String _extractText(Map<String, dynamic>? data) {
    final candidates = data?['candidates'];
    if (candidates is List && candidates.isNotEmpty) {
      final content = candidates.first['content'];
      final parts = content is Map ? content['parts'] : null;
      if (parts is List && parts.isNotEmpty) {
        final buf = StringBuffer();
        for (final part in parts) {
          if (part is Map && part['text'] is String) {
            buf.write(part['text']);
          }
        }
        final out = buf.toString().trim();
        if (out.isNotEmpty) return out;
      }
    }
    throw const AiException('AI không trả về nội dung. Vui lòng thử lại.');
  }

  static String _audioMimeType(String filePath) {
    return switch (p.extension(filePath).toLowerCase()) {
      '.m4a' || '.mp4' => 'audio/mp4',
      '.mp3' => 'audio/mpeg',
      '.webm' => 'audio/webm',
      '.opus' || '.ogg' => 'audio/ogg',
      '.wav' => 'audio/wav',
      '.flac' => 'audio/flac',
      '.aac' => 'audio/aac',
      _ => 'audio/mp4',
    };
  }
}
