import '../progress_db/progress_database.dart' show ChatMessageRow;
import 'chat_models.dart';

/// Số tin `user`/`assistant` gần nhất gửi kèm mỗi lần (cửa sổ trượt, kế hoạch §1.3).
const chatWindowSize = 12;

/// Dựng các lượt gửi lên API từ lịch sử phiên: bỏ `system_note` và tin `error`, giữ tối đa [window] tin cuối,
/// bỏ các lượt `model` đứng đầu (Gemini cần bắt đầu bằng lượt `user`), gộp các lượt liên tiếp cùng vai.
List<ChatTurn> buildChatTurns(Iterable<ChatMessageRow> messages, {int window = chatWindowSize}) {
  final usable = [
    for (final m in messages)
      if ((m.role == ChatRole.user || m.role == ChatRole.assistant) &&
          m.status != ChatStatus.error &&
          m.content.trim().isNotEmpty)
        m,
  ];
  final recent = usable.length > window ? usable.sublist(usable.length - window) : usable;
  final out = <ChatTurn>[];
  for (final m in recent) {
    final isUser = m.role == ChatRole.user;
    if (out.isEmpty && !isUser) continue;
    if (out.isNotEmpty && out.last.isUser == isUser) {
      out[out.length - 1] = ChatTurn(isUser: isUser, text: '${out.last.text}\n${m.content}');
    } else {
      out.add(ChatTurn(isUser: isUser, text: m.content));
    }
  }
  return out;
}
