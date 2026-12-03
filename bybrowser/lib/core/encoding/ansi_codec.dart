/// Bảng mã một byte Windows-1252 (Tây Âu) và Windows-1258 (tiếng Việt) —
/// dùng cho file CSV/TXT "ANSI" do Excel / Notepad tiếng Việt xuất ra.
library;

/// Ký tự thay thế cho byte không xác định.
const int _undef = 0xFFFD;

/// 0x80–0x9F của Windows-1252.
const List<int> _cp1252High = [
  0x20AC, _undef, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
  0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, _undef, 0x017D, _undef,
  _undef, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, _undef, 0x017E, 0x0178,
];

/// 0x80–0x9F của Windows-1258.
const List<int> _cp1258Ctl = [
  0x20AC, _undef, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
  0x02C6, 0x2030, _undef, 0x2039, 0x0152, _undef, _undef, _undef,
  _undef, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, _undef, 0x203A, 0x0153, _undef, _undef, 0x0178,
];

/// 0xC0–0xFF của Windows-1258 khác Latin-1 ở các vị trí sau.
const Map<int, int> _cp1258Diff = {
  0xC3: 0x0102, 0xCC: 0x0300, 0xD0: 0x0110, 0xD2: 0x0309, 0xD5: 0x01A0,
  0xDD: 0x01AF, 0xDE: 0x0303, 0xE3: 0x0103, 0xEC: 0x0301, 0xF0: 0x0111,
  0xF2: 0x0323, 0xF5: 0x01A1, 0xFD: 0x01B0, 0xFE: 0x20AB,
};

int _cp1252ToUnicode(int b) {
  if (b >= 0x80 && b <= 0x9F) return _cp1252High[b - 0x80];
  return b;
}

int _cp1258ToUnicode(int b) {
  if (b >= 0x80 && b <= 0x9F) return _cp1258Ctl[b - 0x80];
  return _cp1258Diff[b] ?? b;
}

// ------------------------------------------------- dựng sẵn / tách dấu tiếng Việt

/// Thứ tự dấu thanh: huyền, sắc, hỏi, ngã, nặng.
const List<int> _tones = [0x0300, 0x0301, 0x0309, 0x0303, 0x0323];

/// Nguyên âm gốc → 5 ký tự dựng sẵn theo thứ tự [_tones].
const Map<String, String> _vnPrecomposed = {
  'a': 'àáảãạ', 'ă': 'ằắẳẵặ', 'â': 'ầấẩẫậ', 'e': 'èéẻẽẹ', 'ê': 'ềếểễệ',
  'i': 'ìíỉĩị', 'o': 'òóỏõọ', 'ô': 'ồốổỗộ', 'ơ': 'ờớởỡợ', 'u': 'ùúủũụ',
  'ư': 'ừứửữự', 'y': 'ỳýỷỹỵ',
  'A': 'ÀÁẢÃẠ', 'Ă': 'ẰẮẲẴẶ', 'Â': 'ẦẤẨẪẬ', 'E': 'ÈÉẺẼẸ', 'Ê': 'ỀẾỂỄỆ',
  'I': 'ÌÍỈĨỊ', 'O': 'ÒÓỎÕỌ', 'Ô': 'ỒỐỔỖỘ', 'Ơ': 'ỜỚỞỠỢ', 'U': 'ÙÚỦŨỤ',
  'Ư': 'ỪỨỬỮỰ', 'Y': 'ỲÝỶỸỴ',
};

/// (gốc, dấu) → ký tự dựng sẵn.
final Map<int, Map<int, int>> _compose = () {
  final m = <int, Map<int, int>>{};
  _vnPrecomposed.forEach((base, forms) {
    final b = base.codeUnitAt(0);
    for (var i = 0; i < _tones.length; i++) {
      m.putIfAbsent(b, () => {})[_tones[i]] = forms.codeUnitAt(i);
    }
  });
  return m;
}();

/// Ký tự dựng sẵn → (gốc, dấu).
final Map<int, (int, int)> _decompose = () {
  final m = <int, (int, int)>{};
  _compose.forEach((base, tones) {
    tones.forEach((tone, pre) => m[pre] = (base, tone));
  });
  return m;
}();

/// Unicode → byte Windows-1258.
final Map<int, int> _unicodeTo1258 = () {
  final m = <int, int>{};
  for (var b = 0xFF; b >= 0; b--) {
    final u = _cp1258ToUnicode(b);
    if (u != _undef) m[u] = b;
  }
  return m;
}();

final Map<int, int> _unicodeTo1252 = () {
  final m = <int, int>{};
  for (var b = 0xFF; b >= 0; b--) {
    final u = _cp1252ToUnicode(b);
    if (u != _undef) m[u] = b;
  }
  return m;
}();

class AnsiCodec {
  AnsiCodec._();

  static String decode1252(List<int> bytes) =>
      String.fromCharCodes(bytes.map(_cp1252ToUnicode));

  /// Giải mã Windows-1258 và ghép dấu thanh rời vào nguyên âm (dạng dựng sẵn)
  /// để hiển thị/tìm kiếm như văn bản Unicode thông thường.
  static String decode1258(List<int> bytes) {
    final out = <int>[];
    for (final b in bytes) {
      final u = _cp1258ToUnicode(b);
      if (out.isNotEmpty && _tones.contains(u)) {
        final composed = _compose[out.last]?[u];
        if (composed != null) {
          out[out.length - 1] = composed;
          continue;
        }
      }
      out.add(u);
    }
    return String.fromCharCodes(out);
  }

  /// Ký tự không biểu diễn được thay bằng `?`.
  static List<int> encode1252(String text) => [
        for (final r in text.runes) _unicodeTo1252[r] ?? 0x3F,
      ];

  static List<int> encode1258(String text) {
    final out = <int>[];
    for (final r in text.runes) {
      final direct = _unicodeTo1258[r];
      if (direct != null) {
        out.add(direct);
        continue;
      }
      final parts = _decompose[r];
      if (parts != null) {
        final base = _unicodeTo1258[parts.$1];
        final tone = _unicodeTo1258[parts.$2];
        if (base != null && tone != null) {
          out
            ..add(base)
            ..add(tone);
          continue;
        }
      }
      out.add(0x3F);
    }
    return out;
  }

  /// Đoán file ANSI có phải tiếng Việt (Windows-1258) không: có byte dấu thanh
  /// rời (0xCC, 0xD2, 0xDE, 0xEC, 0xF2) hoặc chữ đặc trưng (Ă, Đ, Ơ, Ư…).
  static bool looksVietnamese1258(List<int> bytes) {
    const toneBytes = {0xCC, 0xD2, 0xDE, 0xEC, 0xF2};
    const vnLetters = {0xC3, 0xE3, 0xD0, 0xF0, 0xD5, 0xF5, 0xDD, 0xFD};
    var tone = 0, letters = 0;
    for (var i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      if (toneBytes.contains(b)) {
        // Dấu thanh rời thường đứng ngay sau một chữ cái.
        if (i > 0 && _isLetterByte(bytes[i - 1])) tone++;
      } else if (vnLetters.contains(b)) {
        letters++;
      }
    }
    return tone >= 1 || letters >= 2;
  }

  static bool hasCp1252Specials(List<int> bytes) =>
      bytes.any((b) => b >= 0x80 && b <= 0x9F);

  static bool _isLetterByte(int b) =>
      (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || b >= 0xC0;
}
