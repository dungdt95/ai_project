import 'chat_models.dart';

/// Cổng gọi LLM cho chat (DEV_RULES §9.1): chỗ DUY NHẤT dùng mạng của chat. Cài đặt hiện tại: `GeminiClient`.
/// Đổi nhà cung cấp/API (vd Interactions API) chỉ cần viết lớp khác, UI không đổi.
abstract interface class ChatLlmClient {
  /// Gửi [request] và trả luồng mảnh phản hồi. Mọi lỗi (kể cả mạng) được trả dưới dạng [ChatError] trong luồng
  /// rồi đóng luồng, không ném ngoại lệ. Huỷ subscription = huỷ request đang chạy.
  Stream<ChatDelta> stream(ChatRequest request);
}

/// "Kiểm tra kết nối": 1 request stream ngắn. Trả `null` nếu ổn, ngược lại trả [ChatError] (kể cả bị chặn → `other`).
Future<ChatError?> checkChatConnection(ChatLlmClient client, String model) async {
  final req = ChatRequest(
    model: model,
    systemPrompt: 'Trả lời cực ngắn.',
    turns: const [ChatTurn(isUser: true, text: 'Trả lời: OK')],
    maxOutputTokens: 64,
  );
  await for (final d in client.stream(req)) {
    switch (d) {
      case ChatError():
        return d;
      case ChatFallback():
        continue; // model chính quá tải, client đã tự chuyển model dự phòng: chờ kết quả lượt dự phòng
      case ChatText() || ChatFinish():
        return null;
      case ChatBlocked():
        return null; // server trả lời được (dù chặn nội dung) nghĩa là key/model hoạt động
    }
  }
  return const ChatError(ChatErrorCode.badResponse);
}
