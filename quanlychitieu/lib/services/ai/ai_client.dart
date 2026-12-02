import 'dart:typed_data';

enum AiErrorCode { invalidKey, quota, network, timeout, badResponse, disabled }

/// Lỗi gọi AI; [message] là tiếng Việt, hiển thị thẳng cho người dùng.
class AiException implements Exception {
  final AiErrorCode code;
  final String message;
  const AiException(this.code, this.message);

  const AiException.disabled()
      : code = AiErrorCode.disabled,
        message = 'Tính năng AI đang tắt hoặc chưa có khóa API. Hãy bật trong Cài đặt > Trợ lý AI.';

  @override
  String toString() => 'AiException(${code.name})';
}

/// Hàm AI được phép gọi; [parameters] theo schema OpenAPI của Gemini (kiểu viết HOA).
class AiToolDeclaration {
  final String name;
  final String description;
  final Map<String, dynamic> parameters;
  const AiToolDeclaration(this.name, this.description, this.parameters);
}

class AiToolCall {
  final String name;
  final Map<String, dynamic> args;
  const AiToolCall(this.name, this.args);
}

class AiToolResult {
  final String name;
  final Map<String, dynamic> response;
  const AiToolResult(this.name, this.response);
}

/// Một lượt trong hội thoại. [raw] là phần nội dung gốc của nhà cung cấp (nếu có), để gửi lại
/// nguyên vẹn ở vòng sau (Gemini cần giữ nguyên phần gọi hàm).
class AiMessage {
  final String role; // 'user' | 'model' | 'tool'
  final String? text;
  final List<AiToolCall> calls;
  final List<AiToolResult> results;
  final Object? raw;

  const AiMessage._(this.role, this.text, this.calls, this.results, this.raw);
  const AiMessage.user(String text) : this._('user', text, const [], const [], null);
  const AiMessage.model({String? text, List<AiToolCall> calls = const [], Object? raw})
      : this._('model', text, calls, const [], raw);
  const AiMessage.tool(List<AiToolResult> results) : this._('tool', null, const [], results, null);
}

class AiChatReply {
  final String? text;
  final List<AiToolCall> calls;
  final Object? raw;
  const AiChatReply({this.text, this.calls = const [], this.raw});
}

abstract class AiClient {
  /// Trả về một đối tượng JSON theo [schema]. [imageBytes] kèm [mimeType] cho tác vụ đọc ảnh.
  Future<Map<String, dynamic>> generateJson(
    String prompt,
    Map<String, dynamic> schema, {
    Uint8List? imageBytes,
    String? mimeType,
  });

  /// Một lượt hội thoại, có thể trả về yêu cầu gọi hàm trong [tools].
  Future<AiChatReply> chat(
    List<AiMessage> history, {
    String? systemInstruction,
    List<AiToolDeclaration> tools = const [],
  });
}
