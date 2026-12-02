/// Chuẩn hóa tiếng Việt để so khớp: chữ thường, bỏ dấu, `đ` → `d`.
///
/// Mỗi ký tự có dấu dựng sẵn (NFC) đổi thành đúng một ký tự nên độ dài và vị trí
/// được giữ nguyên — vị trí tìm thấy trên chuỗi đã chuẩn hóa dùng được trên câu gốc.
String foldVietnamese(String input) {
  final buf = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    final ch = String.fromCharCode(rune);
    buf.write(_foldMap[ch] ?? ch);
  }
  return buf.toString();
}

/// Thay các đoạn [spans] (start, end) bằng khoảng trắng, giữ nguyên độ dài.
String blankSpans(String text, Iterable<(int, int)> spans) {
  final chars = text.split('');
  for (final (s, e) in spans) {
    for (var i = s; i < e && i < chars.length; i++) {
      chars[i] = ' ';
    }
  }
  return chars.join();
}

const _foldGroups = <String, String>{
  'a': 'àáảãạăằắẳẵặâầấẩẫậ',
  'e': 'èéẻẽẹêềếểễệ',
  'i': 'ìíỉĩị',
  'o': 'òóỏõọôồốổỗộơờớởỡợ',
  'u': 'ùúủũụưừứửữự',
  'y': 'ỳýỷỹỵ',
  'd': 'đ',
};

final Map<String, String> _foldMap = {
  for (final e in _foldGroups.entries)
    for (final ch in e.value.split('')) ch: e.key,
};
