import '../ruby/ruby.dart';
import 'grammar_cloze.dart';

/// Khoảng ký tự nửa mở `[start, end)` trên chuỗi đã bỏ ruby (`stripRuby`), theo chỉ số UTF-16.
typedef HighlightRange = ({int start, int end});

/// Khoảng cần tô của mẫu [pattern] trong câu ví dụ ruby [rubyJp]; dùng đúng heuristic của `makeGrammarCloze`
/// (M7) nên cụm được tô trùng cụm bị che khi ôn cloze. Không khớp / ruby sai → `null` (không tô).
/// [highlight] (M10) có mặt và xuất hiện trong câu thì được ưu tiên hơn heuristic.
HighlightRange? grammarHighlightRange(String rubyJp, {required String pattern, String? highlight}) {
  final r = makeGrammarCloze(rubyJp, pattern: pattern, highlight: highlight);
  if (r == null) return null;
  final start = stripRuby(r.before).length;
  final end = start + r.answerText.length;
  return end > start ? (start: start, end: end) : null;
}

/// Mở rộng `[start, end)` cho khớp ranh giới ruby: khoảng cắt ngang một khối `{漢字|かな}` thì lấy cả khối.
/// Khoảng được kẹp vào độ dài chuỗi; rỗng/ngoài phạm vi/ruby sai cú pháp → `null`.
HighlightRange? snapRangeToRuby(String rubyJp, int start, int end) {
  final List<RubySegment> segments;
  try {
    segments = parseRuby(rubyJp);
  } on RubyFormatException {
    return null;
  }
  final length = segments.fold<int>(0, (n, s) => n + s.text.length);
  final from = start < 0 ? 0 : start;
  final to = end > length ? length : end;
  if (to <= from) return null;
  var lo = from;
  var hi = to;
  var pos = 0;
  for (final s in segments) {
    final segStart = pos;
    final segEnd = pos + s.text.length;
    pos = segEnd;
    if (!s.hasRuby) continue;
    if (segStart < to && segEnd > from) {
      if (segStart < lo) lo = segStart;
      if (segEnd > hi) hi = segEnd;
    }
  }
  return (start: lo, end: hi);
}
