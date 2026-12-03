import 'package:dio/dio.dart';

/// Ngoại lệ chuẩn hóa khi giao tiếp với Gemini API, kèm thông báo tiếng Việt.
class GeminiApiException implements Exception {
  const GeminiApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;

  static GeminiApiException fromDio(DioException error) {
    final status = error.response?.statusCode;
    final body = error.response?.data;
    String? serverMsg;
    if (body is Map && body['error'] is Map) {
      serverMsg = body['error']['message']?.toString();
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const GeminiApiException(
          'Hết thời gian kết nối tới Gemini AI. Vui lòng kiểm tra mạng và thử lại.',
        );
      case DioExceptionType.connectionError:
        return const GeminiApiException(
          'Không có kết nối mạng. File ghi âm vẫn được lưu an toàn để phân tích lại sau.',
        );
      case DioExceptionType.cancel:
        return const GeminiApiException('Yêu cầu phân tích AI đã bị hủy.');
      case DioExceptionType.badResponse:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        if (status == 400 &&
            (serverMsg?.toLowerCase().contains('api key') ?? false)) {
          return GeminiApiException(
            'Gemini API Key không hợp lệ. Vui lòng kiểm tra lại trong Cài đặt.',
            statusCode: status,
          );
        }
        if (status == 401 || status == 403) {
          return GeminiApiException(
            'API Key không hợp lệ hoặc không có quyền truy cập Gemini API ($status).',
            statusCode: status,
          );
        }
        if (status == 429) {
          return GeminiApiException(
            'Đã vượt giới hạn gọi Gemini API (429). Vui lòng đợi ít phút rồi thử lại.',
            statusCode: status,
          );
        }
        if (status != null && status >= 500) {
          return GeminiApiException(
            'Máy chủ Gemini AI đang bận ($status). Vui lòng thử lại sau.',
            statusCode: status,
          );
        }
        final detail = (serverMsg != null && serverMsg.isNotEmpty)
            ? ': $serverMsg'
            : '';
        return GeminiApiException(
          'Lỗi gọi Gemini API${status != null ? ' ($status)' : ''}$detail',
          statusCode: status,
        );
    }
  }
}
