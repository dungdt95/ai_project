/// Kiểu dữ liệu dùng chung của chat (M12): chế độ, vai, mã lỗi và các mảnh phản hồi của LLM.
library;

/// Giá trị cột `chat_sessions.mode`.
abstract final class ChatMode {
  static const sensei = 'sensei';
  static const free = 'free';
  static const mistakeDrill = 'mistake_drill';
  static const sentenceCoach = 'sentence_coach';
  static const kaiwa = 'kaiwa';

  /// Chế độ gọi LLM (có mạng); `mistake_drill` là bot offline.
  static bool isAi(String mode) => mode != mistakeDrill;
}

/// Giá trị cột `chat_messages.role`.
abstract final class ChatRole {
  static const user = 'user';
  static const assistant = 'assistant';

  /// Ghi chú hệ thống hiển thị trong khung chat, KHÔNG gửi lên API.
  static const systemNote = 'system_note';
}

/// Giá trị cột `chat_messages.status`.
abstract final class ChatStatus {
  static const done = 'done';
  static const error = 'error';

  /// Stream bị ngắt/dừng giữa chừng: giữ phần đã nhận.
  static const partial = 'partial';
}

/// Một lượt trong hội thoại gửi lên LLM. [isUser] false = lượt của model.
class ChatTurn {
  const ChatTurn({required this.isUser, required this.text});

  final bool isUser;
  final String text;

  @override
  bool operator ==(Object other) => other is ChatTurn && other.isUser == isUser && other.text == text;

  @override
  int get hashCode => Object.hash(isUser, text);

  @override
  String toString() => '${isUser ? 'user' : 'model'}: $text';
}

/// Yêu cầu gửi tới [ChatLlmClient]. Không chứa API key (key do client tự đọc từ kho an toàn).
class ChatRequest {
  const ChatRequest({
    required this.model,
    required this.systemPrompt,
    required this.turns,
    required this.maxOutputTokens,
  });

  final String model;
  final String systemPrompt;
  final List<ChatTurn> turns;
  final int maxOutputTokens;
}

/// Mã lỗi của lần gọi LLM; thông báo tiếng Việt tương ứng nằm ở `chat_errors.dart`.
enum ChatErrorCode {
  noKey,
  invalidKey,
  modelNotFound,
  rateLimited,
  network,
  timeout,
  server,
  badRequest,
  badResponse,
  other,
}

/// Mảnh của luồng phản hồi.
sealed class ChatDelta {
  const ChatDelta();
}

/// Một đoạn chữ mới.
class ChatText extends ChatDelta {
  const ChatText(this.text);
  final String text;
}

/// Model chính quá tải (503) nên client đã tự chuyển sang [model] cho lượt này.
class ChatFallback extends ChatDelta {
  const ChatFallback(this.model);
  final String model;
}

/// Kết thúc bình thường (`STOP`, `MAX_TOKENS`, ...).
class ChatFinish extends ChatDelta {
  const ChatFinish(this.reason);
  final String reason;
}

/// Model từ chối trả lời (`promptFeedback.blockReason` hoặc `finishReason=SAFETY`...).
class ChatBlocked extends ChatDelta {
  const ChatBlocked(this.reason);
  final String reason;
}

/// Lỗi có mã. [httpStatus] chỉ để chẩn đoán; không bao giờ chứa key hay nội dung yêu cầu.
class ChatError extends ChatDelta {
  const ChatError(this.code, {this.httpStatus, this.detail});
  final ChatErrorCode code;
  final int? httpStatus;

  /// Chi tiết kỹ thuật ngắn để chẩn đoán (loại exception, `stream_closed`…). KHÔNG chứa key hay nội dung server.
  final String? detail;

  @override
  String toString() =>
      'ChatError($code${httpStatus == null ? '' : ', http $httpStatus'}${detail == null ? '' : ', $detail'})';
}
