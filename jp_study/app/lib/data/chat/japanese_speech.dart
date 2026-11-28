import 'package:jpack_core/jpack_core.dart' show stripRubyLenient;

/// Phần tiếng Nhật của một tin nhắn để đọc to (thuần Dart, để test): bỏ ruby (giữ chữ Hán), bỏ dòng tiếng Việt
/// và các dòng chú thích (`Sửa:`, `Đánh giá:`, `Giải thích:`, `Gợi ý...`, ❌/✅), bỏ phần dịch trong ngoặc.
/// Trả chuỗi rỗng nếu không có dòng tiếng Nhật nào.
String japaneseSpeechText(String message) {
  final out = <String>[];
  for (final raw in message.replaceAll('\r\n', '\n').split('\n')) {
    var line = stripRubyLenient(raw).replaceAll('**', '').trim();
    line = line.replaceFirst(_bullet, '').trim();
    if (line.isEmpty || _skipPrefix.hasMatch(line)) continue;
    line = line.replaceAllMapped(_paren, (m) => _jaCount(m.group(0)!) > _latinCount(m.group(0)!) ? m.group(0)! : '');
    line = line.replaceFirst(_speaker, '');
    // Nhãn tiếng Việt đứng đầu dòng ("Ví dụ: ...") không đọc.
    final label = _label.firstMatch(line);
    if (label != null && _jaCount(line.substring(label.end)) > 0) line = line.substring(label.end);
    line = line.trim();
    if (_jaCount(line) == 0 || _jaCount(line) <= _latinCount(line)) continue;
    out.add(line);
  }
  return out.join('\n');
}

final _bullet = RegExp(r'^[-*•]\s+');
final _skipPrefix = RegExp(r'^(Sửa|Đánh giá|Giải thích|Gợi ý|Lưu ý|Dịch|Nghĩa)|^[❌✅]', caseSensitive: false);
final _paren = RegExp(r'[（(][^）)]*[）)]');
final _speaker = RegExp(r'^[A-Ba-bＡ-Ｂ]\s*[:：]\s*');
final _label = RegExp(r'^[A-Za-zÀ-ỹ ]{1,20}[:：]\s*');

// Hiragana, katakana (gồm ー), chữ Hán, 々.
final _ja = RegExp(r'[ぁ-ヿ㐀-䶿一-鿿々]');
final _latin = RegExp(r'[A-Za-zÀ-ɏḀ-ỿ]');

int _jaCount(String s) => _ja.allMatches(s).length;
int _latinCount(String s) => _latin.allMatches(s).length;
