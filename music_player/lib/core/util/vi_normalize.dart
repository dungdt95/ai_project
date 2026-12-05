/// Bảng bỏ dấu: mỗi chữ cái gốc kèm các biến thể có dấu (chữ thường).
const _vietnameseGroups = {
  'a': 'àáảãạăằắẳẵặâầấẩẫậ',
  'e': 'èéẻẽẹêềếểễệ',
  'i': 'ìíỉĩị',
  'o': 'òóỏõọôồốổỗộơờớởỡợ',
  'u': 'ùúủũụưừứửữự',
  'y': 'ỳýỷỹỵ',
  'd': 'đ',
};

final Map<int, String> _foldMap = {
  for (final e in _vietnameseGroups.entries)
    for (final r in e.value.runes) r: e.key,
};

final _combiningMarks = RegExp('[̀-ͯ]');
final _whitespace = RegExp(r'\s+');

/// Về chữ thường, bỏ dấu tiếng Việt (gồm `đ → d`), gộp khoảng trắng, cắt hai đầu.
/// Dùng để so khớp tìm kiếm/gom nhóm không phân biệt hoa thường và dấu.
String foldVietnamese(String input) {
  // Bỏ dấu dạng tổ hợp (NFD) trước, rồi map dạng dựng sẵn.
  final lower = input.toLowerCase().replaceAll(_combiningMarks, '');
  final sb = StringBuffer();
  for (final r in lower.runes) {
    final m = _foldMap[r];
    if (m != null) {
      sb.write(m);
    } else {
      sb.writeCharCode(r);
    }
  }
  return sb.toString().replaceAll(_whitespace, ' ').trim();
}
