/// Parser cú pháp ruby `{漢字|かな}` dùng trong chuỗi tiếng Nhật của gói.
library;

/// Một đoạn văn bản: [text] là chữ gốc, [ruby] là phần đọc (null nếu là chữ thường).
class RubySegment {
  const RubySegment(this.text, [this.ruby]);

  final String text;
  final String? ruby;

  bool get hasRuby => ruby != null;

  @override
  bool operator ==(Object other) => other is RubySegment && other.text == text && other.ruby == ruby;

  @override
  int get hashCode => Object.hash(text, ruby);

  @override
  String toString() => hasRuby ? '{$text|$ruby}' : text;
}

/// Chuỗi ruby sai cú pháp. [offset] là vị trí (UTF-16) trong chuỗi gốc.
class RubyFormatException implements Exception {
  const RubyFormatException(this.message, this.offset);

  final String message;
  final int offset;

  @override
  String toString() => '$message (vị trí $offset)';
}

/// `true` nếu [s] chỉ gồm hiragana, katakana hoặc `ー`.
bool isKanaOnly(String s) {
  if (s.isEmpty) return false;
  for (final c in s.runes) {
    final hira = c >= 0x3041 && c <= 0x3096;
    final kata = c >= 0x30A1 && c <= 0x30FA;
    if (!(hira || kata || c == 0x30FC)) return false;
  }
  return true;
}

/// Tách [s] thành các đoạn. Ném [RubyFormatException] nếu ngoặc lệch, thiếu `|`,
/// phần chữ gốc rỗng, hoặc phần đọc không phải kana/ー.
List<RubySegment> parseRuby(String s) {
  final out = <RubySegment>[];
  final plain = StringBuffer();
  void flush() {
    if (plain.isNotEmpty) {
      out.add(RubySegment(plain.toString()));
      plain.clear();
    }
  }

  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c == '}') throw RubyFormatException('dấu } không có { tương ứng', i);
    if (c != '{') {
      plain.write(c);
      i++;
      continue;
    }
    var j = i + 1;
    while (j < s.length && s[j] != '}') {
      if (s[j] == '{') throw RubyFormatException('dấu { lồng nhau hoặc thiếu }', j);
      j++;
    }
    if (j >= s.length) throw RubyFormatException('thiếu dấu } đóng', i);
    final inner = s.substring(i + 1, j);
    final bar = inner.indexOf('|');
    if (bar < 0 || bar != inner.lastIndexOf('|')) {
      throw RubyFormatException('ruby phải có đúng một dấu | dạng {漢字|かな}', i);
    }
    final base = inner.substring(0, bar);
    final reading = inner.substring(bar + 1);
    if (base.isEmpty) throw RubyFormatException('phần chữ gốc của ruby bị rỗng', i);
    if (!isKanaOnly(reading)) {
      throw RubyFormatException('phần đọc "$reading" chỉ được chứa hiragana/katakana/ー', i);
    }
    flush();
    out.add(RubySegment(base, reading));
    i = j + 1;
  }
  flush();
  return out;
}

/// Như [parseRuby] nhưng trả `null` thay vì ném lỗi.
List<RubySegment>? tryParseRuby(String s) {
  try {
    return parseRuby(s);
  } on RubyFormatException {
    return null;
  }
}

/// Bỏ ruby, giữ chữ gốc: `{毎朝|まいあさ}パン` → `毎朝パン`. Dùng để sinh audio/hiển thị tắt furigana.
String stripRuby(String s) => parseRuby(s).map((e) => e.text).join();

/// Thay mỗi ruby bằng phần đọc: `{毎朝|まいあさ}パン` → `まいあさパン`.
String toKana(String s) => parseRuby(s).map((e) => e.ruby ?? e.text).join();
