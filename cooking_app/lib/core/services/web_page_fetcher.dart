import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../ai/gemini_client.dart';

/// Lỗi tải trang web (thông điệp tiếng Việt, có gợi ý dán văn bản).
class ImportFetchException extends AiException {
  const ImportFetchException(super.message);
}

const String _pasteHint = 'Hãy dán phần mô tả công thức vào ô văn bản.';

/// Tải HTML của link bài viết do người dùng nhập. Đây là nơi duy nhất ngoài
/// Gemini được dùng mạng (DEV_RULES §10.4); interface để test không cần mạng.
abstract class WebPageFetcher {
  Future<String> fetchHtml(Uri url);
}

class DioWebPageFetcher implements WebPageFetcher {
  /// [dio] mặc định là một Dio RIÊNG, không dùng chung với Gemini nên không
  /// bao giờ gửi header API key tới trang web.
  DioWebPageFetcher([Dio? dio]) : _dio = dio ?? createDio();

  static const Duration timeout = Duration(seconds: 15);
  static const int maxBytes = 2 * 1024 * 1024;

  final Dio _dio;

  static Dio createDio() => Dio(
    BaseOptions(
      connectTimeout: timeout,
      receiveTimeout: timeout,
      sendTimeout: timeout,
      responseType: ResponseType.stream,
      followRedirects: true,
      maxRedirects: 5,
      headers: const {
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36',
        'Accept': 'text/html,application/xhtml+xml',
        'Accept-Language': 'vi,en;q=0.8',
      },
    ),
  );

  @override
  Future<String> fetchHtml(Uri url) async {
    try {
      return await _fetch(url).timeout(timeout);
    } on TimeoutException {
      throw const ImportFetchException(
        'Trang web phản hồi quá chậm (quá 15 giây). $_pasteHint',
      );
    } on DioException catch (e) {
      throw _friendly(e);
    } on SocketException {
      throw const ImportFetchException(
        'Không có kết nối mạng. Hãy kiểm tra Internet rồi thử lại.',
      );
    }
  }

  Future<String> _fetch(Uri url) async {
    final res = await _dio.getUri<ResponseBody>(url);
    final body = res.data;
    final status = res.statusCode ?? 0;
    if (body == null || status < 200 || status >= 300) {
      throw ImportFetchException(
        'Không tải được trang này (mã $status). $_pasteHint',
      );
    }
    final type = (res.headers.value(Headers.contentTypeHeader) ?? '')
        .toLowerCase();
    if (!type.contains('text/html') && !type.contains('application/xhtml')) {
      throw const ImportFetchException(
        'Link này không phải trang web đọc được (không phải HTML). $_pasteHint',
      );
    }
    final declared = int.tryParse(
      res.headers.value(Headers.contentLengthHeader) ?? '',
    );
    if (declared != null && declared > maxBytes) {
      throw const ImportFetchException(
        'Trang web quá nặng (hơn 2 MB). $_pasteHint',
      );
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in body.stream) {
      bytes.add(chunk);
      if (bytes.length > maxBytes) {
        throw const ImportFetchException(
          'Trang web quá nặng (hơn 2 MB). $_pasteHint',
        );
      }
    }
    return _decode(bytes.takeBytes(), type);
  }

  static String _decode(List<int> bytes, String contentType) {
    final charset = RegExp(r'charset=([\w-]+)')
        .firstMatch(contentType)
        ?.group(1);
    if (charset == 'iso-8859-1' || charset == 'windows-1252') {
      return latin1.decode(bytes);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static ImportFetchException _friendly(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const ImportFetchException(
          'Trang web phản hồi quá chậm (quá 15 giây). $_pasteHint',
        );
      case DioExceptionType.connectionError:
        return const ImportFetchException(
          'Không có kết nối mạng hoặc không mở được trang này. $_pasteHint',
        );
      default:
        final code = e.response?.statusCode;
        return ImportFetchException(
          code == null
              ? 'Không tải được trang này. $_pasteHint'
              : 'Không tải được trang này (mã $code). $_pasteHint',
        );
    }
  }
}
