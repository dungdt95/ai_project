/// Tham chiếu tới mục học mà một phiên "Hỏi Sensei" gắn vào; lưu trong `chat_sessions.context_uid`.
/// Dạng chuỗi: `grammar:<uid>` hoặc `question:<uid>[@<chỉ số đáp án đã chọn>]` (uid có thể chứa `:`).
/// Chỉ dùng cục bộ để dựng lại ngữ cảnh — uid KHÔNG bao giờ được gửi lên API.
class ChatContextRef {
  const ChatContextRef.grammar(this.uid) : kind = grammarKind, chosen = null;

  const ChatContextRef.question(this.uid, {this.chosen}) : kind = questionKind;

  static const grammarKind = 'grammar';
  static const questionKind = 'question';

  final String kind;
  final String uid;

  /// Chỉ số đáp án người dùng đã chọn (nếu biết).
  final int? chosen;

  String encode() => '$kind:$uid${chosen == null ? '' : '@$chosen'}';

  /// `null` nếu chuỗi rỗng/không đúng dạng.
  static ChatContextRef? parse(String? s) {
    if (s == null) return null;
    final i = s.indexOf(':');
    if (i <= 0) return null;
    final kind = s.substring(0, i);
    var rest = s.substring(i + 1);
    int? chosen;
    final at = rest.lastIndexOf('@');
    if (at > 0 && int.tryParse(rest.substring(at + 1)) != null) {
      chosen = int.parse(rest.substring(at + 1));
      rest = rest.substring(0, at);
    }
    if (rest.isEmpty) return null;
    return switch (kind) {
      grammarKind => ChatContextRef.grammar(rest),
      questionKind => ChatContextRef.question(rest, chosen: chosen),
      _ => null,
    };
  }
}
