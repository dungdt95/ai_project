/// Tham chiếu tới mục học mà một phiên chat gắn vào; lưu trong `chat_sessions.context_uid`.
/// Dạng chuỗi: `grammar:<uid>`, `question:<uid>[@<chỉ số đáp án đã chọn>]`, `coach:<vocab|grammar>:<uid>`
/// (Sentence Coach) hoặc `kaiwa:<id kịch bản>` (uid có thể chứa `:`).
/// Chỉ dùng cục bộ để dựng lại ngữ cảnh — uid KHÔNG bao giờ được gửi lên API.
class ChatContextRef {
  const ChatContextRef.grammar(this.uid) : kind = grammarKind, chosen = null;

  const ChatContextRef.question(this.uid, {this.chosen}) : kind = questionKind;

  /// Mục đang luyện ở Sentence Coach: [type] là `vocab` hoặc `grammar`.
  ChatContextRef.coach(String type, String itemUid) : kind = coachKind, uid = '$type:$itemUid', chosen = null;

  /// Kịch bản Kaiwa theo id (xem `kaiwa_scenarios.dart`).
  const ChatContextRef.kaiwa(this.uid) : kind = kaiwaKind, chosen = null;

  static const grammarKind = 'grammar';
  static const questionKind = 'question';
  static const coachKind = 'coach';
  static const kaiwaKind = 'kaiwa';

  final String kind;
  final String uid;

  /// Chỉ số đáp án người dùng đã chọn (nếu biết).
  final int? chosen;

  String encode() => '$kind:$uid${chosen == null ? '' : '@$chosen'}';

  /// Với kind `coach`: loại mục (`vocab`/`grammar`) và uid thật của mục.
  ({String type, String uid})? get coachItem {
    if (kind != coachKind) return null;
    final i = uid.indexOf(':');
    return i <= 0 ? null : (type: uid.substring(0, i), uid: uid.substring(i + 1));
  }

  /// `null` nếu chuỗi rỗng/không đúng dạng.
  static ChatContextRef? parse(String? s) {
    if (s == null) return null;
    final i = s.indexOf(':');
    if (i <= 0) return null;
    final kind = s.substring(0, i);
    var rest = s.substring(i + 1);
    if (rest.isEmpty) return null;
    if (kind == coachKind) {
      final j = rest.indexOf(':');
      final type = j > 0 ? rest.substring(0, j) : '';
      return (type == 'vocab' || type == 'grammar') && j < rest.length - 1
          ? ChatContextRef.coach(type, rest.substring(j + 1))
          : null;
    }
    if (kind == kaiwaKind) return ChatContextRef.kaiwa(rest);
    int? chosen;
    final at = rest.lastIndexOf('@');
    if (at > 0 && int.tryParse(rest.substring(at + 1)) != null) {
      chosen = int.parse(rest.substring(at + 1));
      rest = rest.substring(0, at);
    }
    return switch (kind) {
      grammarKind => ChatContextRef.grammar(rest),
      questionKind => ChatContextRef.question(rest, chosen: chosen),
      _ => null,
    };
  }
}
