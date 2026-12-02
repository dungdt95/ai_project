import '../../data/models/category.dart';
import 'text_normalizer.dart';

class CategoryMatch {
  final Category category;
  final String keyword; // từ khóa/tên đã khớp (đã chuẩn hóa)
  const CategoryMatch(this.category, this.keyword);
}

/// Từ khóa (không dấu) → tên danh mục mặc định, theo loại. Từ khóa dài thắng từ khóa ngắn
/// khi cùng khớp ("tien dien thoai" thắng "tien"), nên có thể liệt kê cả cụm.
const _expenseKeywords = <String, List<String>>{
  'Ăn uống': [
    'an', 'an sang', 'an trua', 'an toi', 'an vat', 'pho', 'com', 'bun', 'banh mi', 'banh',
    'mi tom', 'cafe', 'ca phe', 'tra sua', 'tra da', 'nuoc ngot', 'nuoc mia', 'sinh to',
    'bia', 'nhau', 'lau', 'nuong', 'quan an', 'do an', 'kem', 'bua sang', 'bua trua',
    'bua toi', 'nha hang', 'di cho', 'thuc pham', 'rau', 'thit', 'hu tieu',
  ],
  'Đi lại': [
    'xang', 'do xang', 'grab', 'gojek', 'taxi', 'xe om', 'gui xe', 've xe', 've tau',
    've may bay', 'bus', 'xe bus', 'xe buyt', 'sua xe', 'rua xe', 'phi cau duong',
    'cau duong', 'dang kiem', 'metro', 'di chuyen', 'tien xe',
  ],
  'Mua sắm': [
    'mua', 'mua sam', 'quan ao', 'ao', 'giay', 'dep', 'tui xach', 'my pham', 'son moi',
    'shopee', 'lazada', 'tiki', 'do dung', 'dien may', 'noi that',
  ],
  'Hóa đơn': [
    'dien', 'tien dien', 'tien nuoc', 'internet', 'wifi', 'tien nha', 'thue nha',
    'dien thoai', 'tien dien thoai', 'nap dien thoai', 'nap tien', 'hoa don', 'gas',
    'tien gas', 'cap quang', 'truyen hinh', 'phi chung cu', 'phi quan ly',
  ],
  'Giải trí': [
    'phim', 'xem phim', 'game', 'karaoke', 'du lich', 'di choi', 'netflix', 'spotify',
    'youtube', 'vui choi', 'concert', 'ca nhac', 'xo so', 'bowling', 'pickleball',
  ],
  'Sức khỏe': [
    'thuoc', 'kham', 'kham benh', 'benh vien', 'bac si', 'nha khoa', 'gym', 'xet nghiem',
    'y te', 'tiem chung', 'vitamin', 'phong kham', 'thuoc men', 'yoga',
  ],
  'Học tập': [
    'hoc', 'hoc phi', 'sach', 'khoa hoc', 'tien hoc', 'sach vo', 'but', 'van phong pham',
    'lop hoc', 'hoc them', 'udemy', 'tai lieu', 'le phi thi',
  ],
};

const _incomeKeywords = <String, List<String>>{
  'Lương': ['luong', 'tien luong', 'nhan luong', 'salary', 'luong thang'],
  'Thưởng': ['thuong', 'tien thuong', 'bonus', 'thuong tet', 'nhan thuong'],
  'Đầu tư': [
    'dau tu', 'tien lai', 'lai suat', 'lai tiet kiem', 'co tuc', 'chung khoan', 'co phieu',
    'crypto',
  ],
  'Quà tặng': [
    'qua tang', 'mung tuoi', 'li xi', 'tien mung', 'duoc cho', 'duoc tang', 'qua sinh nhat',
  ],
};

/// Từ khóa cho thấy đây là khoản thu dù không khớp danh mục thu nào.
const _incomeCues = [
  'luong', 'thuong', 'nhan', 'duoc cho', 'duoc tang', 'thu nhap', 'hoan tien', 'li xi',
  'tien lai', 'ban duoc', 'duoc tra', 'lai suat',
];

/// Chuẩn hóa để so khớp theo ranh giới từ: chỉ còn chữ/số, đơn khoảng trắng, bao hai đầu.
String _padded(String folded) =>
    ' ${folded.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim()} ';

bool _containsWord(String paddedText, String keyword) =>
    paddedText.contains(' $keyword ');

/// Từ bỏ dấu trùng với từ thông dụng khác nghĩa: "thuong" = thưởng / thường,
/// "nhan" = nhận / nhẫn. Khi câu gốc **có gõ dấu** thì bắt buộc đúng dạng có dấu,
/// tránh "ăn trưa bình thường 30k" hay "mua nhẫn 5tr" bị hiểu là khoản thu.
const _ambiguousTokens = {'thuong': 'thưởng', 'nhan': 'nhận', 'luong': 'lương'};

bool _accentOk(String keyword, String? original) {
  if (original == null) return true;
  final lower = original.toLowerCase();
  // Gõ không dấu → không phân biệt được, giữ cách hiểu theo từ điển.
  if (foldVietnamese(lower) == lower) return true;
  for (final token in keyword.split(' ')) {
    final accented = _ambiguousTokens[token];
    if (accented != null && !lower.contains(accented)) return false;
  }
  return true;
}

/// Tên danh mục người dùng: câu có dấu thì phải chứa đúng tên có dấu (Thưởng ≠ thường).
bool _nameAccentOk(String name, String? original) {
  if (original == null) return true;
  final lower = original.toLowerCase();
  if (foldVietnamese(lower) == lower) return true;
  return lower.contains(name.toLowerCase());
}

bool hasIncomeCue(String folded, {String? original}) {
  final padded = _padded(folded);
  return _incomeCues.any((c) => _containsWord(padded, c) && _accentOk(c, original));
}

/// Khớp danh mục cho câu [folded]. Ưu tiên khớp dài nhất; hòa thì ưu tiên tên danh mục
/// người dùng đặt hơn từ điển. [type] giới hạn loại (null = cả hai).
CategoryMatch? matchCategory(String folded, List<Category> categories,
    {String? type, String? original}) {
  final padded = _padded(folded);
  CategoryMatch? best;
  var bestScore = 0.0;

  void consider(Category c, String keyword, double score) {
    if (score > bestScore) {
      best = CategoryMatch(c, keyword);
      bestScore = score;
    }
  }

  for (final c in categories) {
    if (type != null && c.type != type) continue;
    final name = _padded(foldVietnamese(c.name)).trim();
    // "Khác" quá chung chung để làm căn cứ.
    if (name.isEmpty || name == 'khac') continue;
    if (_containsWord(padded, name) && _nameAccentOk(c.name, original)) {
      consider(c, name, name.length + 0.5);
    }
  }

  final dictionaries = {'expense': _expenseKeywords, 'income': _incomeKeywords};
  for (final entry in dictionaries.entries) {
    if (type != null && type != entry.key) continue;
    for (final cat in entry.value.entries) {
      final target = categories.where(
          (c) => c.type == entry.key && foldVietnamese(c.name) == foldVietnamese(cat.key));
      if (target.isEmpty) continue;
      for (final kw in cat.value) {
        if (_containsWord(padded, kw) && _accentOk(kw, original)) {
          consider(target.first, kw, kw.length.toDouble());
        }
      }
    }
  }
  return best;
}
