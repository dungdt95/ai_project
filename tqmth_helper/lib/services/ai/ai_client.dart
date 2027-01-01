import 'dart:typed_data';

enum AiErrorCode { invalidKey, quota, network, timeout, badResponse, disabled }

/// Lỗi gọi AI; [message] là tiếng Việt, hiển thị thẳng cho người dùng.
class AiException implements Exception {
  final AiErrorCode code;
  final String message;

  const AiException(this.code, this.message);

  const AiException.disabled()
      : code = AiErrorCode.disabled,
        message =
            'Chưa bật AI hoặc chưa nhập khóa API Gemini Free. Vào Tab Chiến Báo > Cài đặt AI để nhập khóa miễn phí.';

  @override
  String toString() => 'AiException(${code.name})';
}

abstract class AiClient {
  /// Trả về một đối tượng JSON theo [schema]. [imageBytes] kèm [mimeType] cho tác vụ đọc ảnh.
  Future<Map<String, dynamic>> generateJson(
    String prompt,
    Map<String, dynamic> schema, {
    Uint8List? imageBytes,
    String? mimeType,
  });
}
