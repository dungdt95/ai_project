const Map<String, String> _viFoldTable = {
  'àáảãạăằắẳẵặâầấẩẫậ': 'a',
  'èéẻẽẹêềếểễệ': 'e',
  'ìíỉĩị': 'i',
  'òóỏõọôồốổỗộơờớởỡợ': 'o',
  'ùúủũụưừứửữự': 'u',
  'ỳýỷỹỵ': 'y',
  'đ': 'd',
};

final Map<int, String> _viFoldMap = {
  for (final e in _viFoldTable.entries)
    for (final r in e.key.runes) r: e.value,
};

/// Dấu kết hợp (khi chuỗi ở dạng NFD): U+0300–U+036F.
bool _isCombiningMark(int rune) => rune >= 0x0300 && rune <= 0x036F;

/// Chuẩn hoá để tìm kiếm: chữ thường, bỏ dấu tiếng Việt, `đ` → `d`,
/// gộp khoảng trắng liên tiếp và cắt hai đầu.
String foldVietnamese(String input) {
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    if (_isCombiningMark(rune)) continue;
    buffer.write(_viFoldMap[rune] ?? String.fromCharCode(rune));
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}
