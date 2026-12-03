const Map<String, String> _diacriticMap = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};

final Map<int, String> _charLookup = () {
  final map = <int, String>{};
  _diacriticMap.forEach((base, chars) {
    for (final rune in chars.runes) {
      map[rune] = base;
    }
  });
  return map;
}();

/// Bỏ dấu tiếng Việt và đưa về chữ thường ("Cá kho tộ" -> "ca kho to", "Đậu" -> "dau").
/// Xử lý được cả chuỗi dạng tổ hợp (NFD): các dấu rời U+0300–U+036F bị loại.
String removeDiacritics(String input) {
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    if (rune >= 0x0300 && rune <= 0x036F) continue;
    buffer.write(_charLookup[rune] ?? String.fromCharCode(rune));
  }
  return buffer.toString();
}

/// Chuẩn hoá chuỗi để so khớp tìm kiếm: bỏ dấu, chữ thường, gộp khoảng trắng.
String normalizeSearch(String input) =>
    removeDiacritics(input).replaceAll(RegExp(r'\s+'), ' ').trim();
