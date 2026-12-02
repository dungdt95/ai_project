/// Bảng chia động từ nhóm I (godan) dùng chung cho cloze (nhận diện đuôi) và bộ chia thể.
library;

/// Hiragana hàng "u" → (a, i, e, o) của gốc động từ nhóm I.
const godanRows = <String, (String, String, String, String)>{
  'う': ('わ', 'い', 'え', 'お'),
  'く': ('か', 'き', 'け', 'こ'),
  'ぐ': ('が', 'ぎ', 'げ', 'ご'),
  'す': ('さ', 'し', 'せ', 'そ'),
  'つ': ('た', 'ち', 'て', 'と'),
  'ぬ': ('な', 'に', 'ね', 'の'),
  'ぶ': ('ば', 'び', 'べ', 'ぼ'),
  'む': ('ま', 'み', 'め', 'も'),
  'る': ('ら', 'り', 'れ', 'ろ'),
};

/// Âm tiện thể て/た: kana thay đuôi + dùng で/だ (true) hay て/た (false).
const godanOnbin = <String, (String, bool)>{
  'う': ('っ', false),
  'つ': ('っ', false),
  'る': ('っ', false),
  'く': ('い', false),
  'ぐ': ('い', true),
  'す': ('し', false),
  'ぬ': ('ん', true),
  'ぶ': ('ん', true),
  'む': ('ん', true),
};
