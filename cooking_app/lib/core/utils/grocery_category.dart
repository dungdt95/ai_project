import 'vn_text.dart';

/// Nhóm khu vực khi đi chợ / xếp tủ lạnh (PLAN_PHASE2 §2.1).
enum GroceryCategory {
  rauCu('rau_cu', 'Rau củ, trái cây'),
  thitCa('thit_ca', 'Thịt, cá, hải sản, trứng'),
  kho('kho', 'Gia vị, đồ khô, gạo, mì'),
  suaDongLanh('sua_dong_lanh', 'Sữa, đậu hũ, đồ đông lạnh'),
  khac('khac', 'Khác');

  const GroceryCategory(this.code, this.label);

  final String code;
  final String label;

  /// Mã lạ/thiếu → [khac] (dữ liệu DB/sao lưu hỏng không được làm app lỗi).
  static GroceryCategory fromCode(Object? code) {
    for (final c in values) {
      if (c.code == code) return c;
    }
    return khac;
  }
}

// Từ khoá CÓ DẤU (tên có dấu so có dấu để không nhầm bò/bơ, cá/cà, giá/gia vị);
// tên gõ không dấu thì so bản bỏ dấu. Cụm nhiều từ thắng cụm ít từ, hòa thì
// nhóm khai báo trước thắng.
const Map<GroceryCategory, List<String>> _keywords = {
  GroceryCategory.thitCa: [
    'thịt',
    'cá',
    'tôm',
    'mực',
    'trứng',
    'sườn',
    'gà',
    'bò',
    'heo',
    'lợn',
    'vịt',
    'cua',
    'ghẹ',
    'ngao',
    'sò',
    'hến',
    'ốc',
    'lòng',
    'chân giò',
    'nạc',
    'giò',
    'chả',
    'xúc xích',
    'lạp xưởng',
    'bạch tuộc',
    'cá hồi',
    'ba chỉ',
  ],
  GroceryCategory.rauCu: [
    'rau',
    'cải',
    'cà',
    'cà chua',
    'cà rốt',
    'cà tím',
    'cà pháo',
    'hành',
    'tỏi',
    'gừng',
    'ớt',
    'bí',
    'bí đỏ',
    'mướp',
    'mướp đắng',
    'khổ qua',
    'đậu que',
    'đậu bắp',
    'đậu hà lan',
    'khoai',
    'chanh',
    'lá chanh',
    'sả',
    'nấm',
    'bắp',
    'củ',
    'giá',
    'giá đỗ',
    'dưa leo',
    'dưa chuột',
    'xà lách',
    'bông cải',
    'súp lơ',
    'su su',
    'bầu',
    'muống',
    'rau muống',
    'ngò',
    'ngò gai',
    'thơm',
    'dứa',
    'dừa',
    'bơ',
    'chuối',
    'cam',
    'táo',
    'xoài',
    'đu đủ',
    'nho',
    'lê',
    'bạc hà',
    'dọc mùng',
    'riềng',
    'nghệ',
    'hẹ',
    'tía tô',
    'kinh giới',
    'thì là',
    'lá lốt',
    'rau răm',
  ],
  GroceryCategory.kho: [
    'nước mắm',
    'đường',
    'muối',
    'tiêu',
    'hạt tiêu',
    'dầu ăn',
    'hạt nêm',
    'gạo',
    'mì',
    'miến',
    'phở',
    'bột',
    'me',
    'nước me',
    'mè',
    'bún',
    'bánh',
    'nước tương',
    'tương',
    'giấm',
    'dầu hào',
    'dầu mè',
    'đậu phộng',
    'đậu xanh',
    'đậu đen',
    'đậu nành',
    'bột ngọt',
    'tương ớt',
    'nước màu',
    'mật ong',
    'vừng',
    'lạc',
    'nếp',
    'gia vị',
    'mộc nhĩ',
    'nấm mèo',
    'nấm hương',
    'hành phi',
    'tỏi phi',
    'quế',
    'hoa hồi',
    'sa tế',
    'ngũ vị hương',
    'nước cốt dừa',
  ],
  GroceryCategory.suaDongLanh: [
    'đậu hũ',
    'đậu phụ',
    'sữa',
    'phô mai',
    'sữa chua',
    'kem',
    'đông lạnh',
    'bơ lạt',
    'bơ thực vật',
  ],
};

class _Phrase {
  _Phrase(this.accented, this.plain, this.category);
  final List<String> accented;
  final List<String> plain;
  final GroceryCategory category;
}

final List<_Phrase> _phrases = [
  for (final entry in _keywords.entries)
    for (final w in entry.value)
      _Phrase(_tokens(w), _tokens(removeDiacritics(w)), entry.key),
];

List<String> _tokens(String s) => s
    .toLowerCase()
    .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
    .where((w) => w.isNotEmpty)
    .toList();

/// Có dấu dựng sẵn (NFC). Chuỗi dấu rời (NFD) hoặc không dấu → so không dấu.
bool _isPrecomposedAccented(String s) {
  if (RegExp(r'[̀-ͯ]').hasMatch(s)) return false;
  return removeDiacritics(s) != s.toLowerCase();
}

/// Phân nhóm nguyên liệu theo từ khoá, khớp theo **từ** nguyên vẹn: cụm dài hơn
/// thắng, hòa thì cụm xuất hiện trước (rồi nhóm khai báo trước) thắng.
/// Không khớp gì → [GroceryCategory.khac].
GroceryCategory categorizeIngredient(String name) {
  final accented = _isPrecomposedAccented(name);
  final words = _tokens(accented ? name : removeDiacritics(name));
  if (words.isEmpty) return GroceryCategory.khac;
  GroceryCategory best = GroceryCategory.khac;
  var bestLen = 0;
  var bestStart = words.length;
  for (final p in _phrases) {
    final kw = accented ? p.accented : p.plain;
    final n = kw.length;
    for (var i = 0; i + n <= words.length; i++) {
      var ok = true;
      for (var j = 0; j < n; j++) {
        if (words[i + j] != kw[j]) {
          ok = false;
          break;
        }
      }
      if (!ok) continue;
      if (n > bestLen || (n == bestLen && i < bestStart)) {
        best = p.category;
        bestLen = n;
        bestStart = i;
      }
      break;
    }
  }
  return best;
}
