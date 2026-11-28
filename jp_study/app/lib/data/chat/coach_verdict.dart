/// Nhãn đánh giá của Sentence Coach, đọc từ dòng `Đánh giá: ...` trong câu trả lời (thuần Dart, để test).
enum CoachVerdict {
  correct('Đúng'),
  close('Gần đúng'),
  wrong('Sai');

  const CoachVerdict(this.label);

  final String label;
}

// Chấp nhận `**Đánh giá:** Đúng`, gạch đầu dòng, dấu `:`/`：`, hoa/thường; "Gần đúng" kiểm tra trước "Đúng".
final _verdictLine = RegExp(
  r'^\s*(?:[-*•]\s*)?\**\s*Đánh giá\s*[:：]?\s*\**\s*[:：]?\s*\**\s*(Gần đúng|Đúng|Sai)\b',
  caseSensitive: false,
);

CoachVerdict? _fromWord(String w) => switch (w.toLowerCase()) {
  'gần đúng' => CoachVerdict.close,
  'đúng' => CoachVerdict.correct,
  'sai' => CoachVerdict.wrong,
  _ => null,
};

/// Đánh giá ở dòng `Đánh giá:` đầu tiên của [message]; `null` nếu không có/không đọc được (hiển thị như thường).
CoachVerdict? parseCoachVerdict(String message) {
  for (final line in message.replaceAll('\r\n', '\n').split('\n')) {
    final m = _verdictLine.firstMatch(line);
    if (m != null) return _fromWord(m.group(1)!);
  }
  return null;
}

/// [message] bỏ dòng `Đánh giá:` (đã hiện thành chip). Không có dòng đó thì trả nguyên văn.
String withoutVerdictLine(String message) {
  final lines = message.replaceAll('\r\n', '\n').split('\n');
  final i = lines.indexWhere(_verdictLine.hasMatch);
  if (i < 0) return message;
  return (lines..removeAt(i)).join('\n').trim();
}
