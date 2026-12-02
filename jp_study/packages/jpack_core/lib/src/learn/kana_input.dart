/// Nhập kana bằng romaji (Hepburn + kunrei phổ biến) và so đáp án gõ kana. Dart thuần.
library;

const _vowels = 'aiueo';

/// Bảng romaji → hiragana (khoá dài nhất 4 ký tự, vd `xtsu`).
const _table = <String, String>{
  'a': 'あ', 'i': 'い', 'u': 'う', 'e': 'え', 'o': 'お',
  'ka': 'か', 'ki': 'き', 'ku': 'く', 'ke': 'け', 'ko': 'こ',
  'ga': 'が', 'gi': 'ぎ', 'gu': 'ぐ', 'ge': 'げ', 'go': 'ご',
  'sa': 'さ', 'si': 'し', 'shi': 'し', 'su': 'す', 'se': 'せ', 'so': 'そ',
  'za': 'ざ', 'zi': 'じ', 'ji': 'じ', 'zu': 'ず', 'ze': 'ぜ', 'zo': 'ぞ',
  'ta': 'た', 'ti': 'ち', 'chi': 'ち', 'tu': 'つ', 'tsu': 'つ', 'te': 'て', 'to': 'と',
  'da': 'だ', 'di': 'ぢ', 'du': 'づ', 'de': 'で', 'do': 'ど',
  'na': 'な', 'ni': 'に', 'nu': 'ぬ', 'ne': 'ね', 'no': 'の',
  'ha': 'は', 'hi': 'ひ', 'hu': 'ふ', 'fu': 'ふ', 'he': 'へ', 'ho': 'ほ',
  'ba': 'ば', 'bi': 'び', 'bu': 'ぶ', 'be': 'べ', 'bo': 'ぼ',
  'pa': 'ぱ', 'pi': 'ぴ', 'pu': 'ぷ', 'pe': 'ぺ', 'po': 'ぽ',
  'ma': 'ま', 'mi': 'み', 'mu': 'む', 'me': 'め', 'mo': 'も',
  'ya': 'や', 'yu': 'ゆ', 'yo': 'よ',
  'ra': 'ら', 'ri': 'り', 'ru': 'る', 're': 'れ', 'ro': 'ろ',
  'wa': 'わ', 'wo': 'を', 'wi': 'うぃ', 'we': 'うぇ',
  'vu': 'ゔ', 'va': 'ゔぁ', 'vi': 'ゔぃ', 've': 'ゔぇ', 'vo': 'ゔぉ',
  // Âm ghép (youon).
  'kya': 'きゃ', 'kyu': 'きゅ', 'kyo': 'きょ',
  'gya': 'ぎゃ', 'gyu': 'ぎゅ', 'gyo': 'ぎょ',
  'sha': 'しゃ', 'shu': 'しゅ', 'sho': 'しょ', 'she': 'しぇ',
  'sya': 'しゃ', 'syu': 'しゅ', 'syo': 'しょ',
  'ja': 'じゃ', 'ju': 'じゅ', 'jo': 'じょ', 'je': 'じぇ',
  'jya': 'じゃ', 'jyu': 'じゅ', 'jyo': 'じょ',
  'zya': 'じゃ', 'zyu': 'じゅ', 'zyo': 'じょ',
  'cha': 'ちゃ', 'chu': 'ちゅ', 'cho': 'ちょ', 'che': 'ちぇ',
  'tya': 'ちゃ', 'tyu': 'ちゅ', 'tyo': 'ちょ',
  'dya': 'ぢゃ', 'dyu': 'ぢゅ', 'dyo': 'ぢょ',
  'nya': 'にゃ', 'nyu': 'にゅ', 'nyo': 'にょ',
  'hya': 'ひゃ', 'hyu': 'ひゅ', 'hyo': 'ひょ',
  'bya': 'びゃ', 'byu': 'びゅ', 'byo': 'びょ',
  'pya': 'ぴゃ', 'pyu': 'ぴゅ', 'pyo': 'ぴょ',
  'mya': 'みゃ', 'myu': 'みゅ', 'myo': 'みょ',
  'rya': 'りゃ', 'ryu': 'りゅ', 'ryo': 'りょ',
  'fa': 'ふぁ', 'fi': 'ふぃ', 'fe': 'ふぇ', 'fo': 'ふぉ',
  'tsa': 'つぁ', 'tsi': 'つぃ', 'tse': 'つぇ', 'tso': 'つぉ',
  'thi': 'てぃ', 'dhi': 'でぃ',
  // Chữ nhỏ.
  'xa': 'ぁ', 'xi': 'ぃ', 'xu': 'ぅ', 'xe': 'ぇ', 'xo': 'ぉ',
  'xya': 'ゃ', 'xyu': 'ゅ', 'xyo': 'ょ', 'xwa': 'ゎ',
  'xtu': 'っ', 'xtsu': 'っ',
};

bool _isVowel(String? c) => c != null && c.length == 1 && _vowels.contains(c);

bool _isAsciiLetter(String c) {
  final u = c.codeUnitAt(0);
  return u >= 0x61 && u <= 0x7A;
}

/// Chuyển romaji trong [input] sang hiragana; ký tự không phải romaji (kana, kanji, dấu câu) giữ nguyên.
///
/// Dùng được khi người dùng đang gõ: phần romaji chưa đủ (vd `k`, `sh`) được giữ nguyên chờ ký tự sau.
/// Chữ `n` ở cuối chuỗi cũng được giữ (có thể là `na`…) trừ khi [finalize] = `true` (lúc chấm đáp án) thì thành `ん`.
/// `nn` / `n'` → `ん`; phụ âm đôi (`tt`, `kk`, `tch`) → `っ`; `-` → `ー`.
String romajiToHiragana(String input, {bool finalize = false}) {
  final s = input.toLowerCase();
  final out = StringBuffer();
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c == '-') {
      out.write('ー');
      i++;
      continue;
    }
    if (!_isAsciiLetter(c)) {
      out.write(c);
      i++;
      continue;
    }
    final next = i + 1 < s.length ? s[i + 1] : null;
    if (c == 'n') {
      if (next == null) {
        out.write(finalize ? 'ん' : 'n');
        i++;
        continue;
      }
      if (next == "'") {
        out.write('ん');
        i += 2;
        continue;
      }
      if (next == 'n') {
        final after = i + 2 < s.length ? s[i + 2] : null;
        // `nna` = ん + な; `nn` đứng trước phụ âm/cuối chuỗi = ん (nuốt cả hai chữ n).
        out.write('ん');
        i += (_isVowel(after) || after == 'y') ? 1 : 2;
        continue;
      }
      if (!_isVowel(next) && next != 'y') {
        out.write('ん');
        i++;
        continue;
      }
    }
    // Phụ âm đôi → っ (không áp cho n và nguyên âm).
    if (next == c && !_isVowel(c) && c != 'n') {
      out.write('っ');
      i++;
      continue;
    }
    if (c == 't' && s.startsWith('ch', i + 1)) {
      out.write('っ');
      i++;
      continue;
    }
    String? kana;
    var len = 0;
    for (var l = 4; l >= 1 && kana == null; l--) {
      if (i + l > s.length) continue;
      final k = _table[s.substring(i, i + l)];
      if (k != null) {
        kana = k;
        len = l;
      }
    }
    if (kana == null) {
      out.write(c); // romaji dở dang, giữ nguyên
      i++;
    } else {
      out.write(kana);
      i += len;
    }
  }
  return out.toString();
}

/// Chuẩn hoá để so đáp án kana: chữ/số full-width → ASCII, katakana → hiragana, bỏ mọi khoảng trắng,
/// bỏ dấu `・`/`〜`/`～`, ASCII thành chữ thường. (NFKC đơn giản, không cần package.)
String normalizeKanaAnswer(String s) {
  final b = StringBuffer();
  for (var c in s.runes) {
    if (c >= 0xFF01 && c <= 0xFF5E) c -= 0xFEE0; // full-width ASCII (kể cả ～ → ~)
    if (c == 0x3000) continue; // khoảng trắng ideographic
    if (c >= 0x30A1 && c <= 0x30F6) c -= 0x60; // katakana → hiragana
    final ch = String.fromCharCode(c);
    if (RegExp(r'\s').hasMatch(ch) || ch == '・' || ch == '〜' || ch == '~') continue;
    b.write(ch.toLowerCase());
  }
  return b.toString();
}

/// Đáp án gõ [input] (kana hoặc romaji) có đúng [reading] không (bỏ qua hiragana/katakana, khoảng trắng).
bool isKanaAnswerCorrect(String input, String reading) {
  final expected = normalizeKanaAnswer(reading);
  if (expected.isEmpty) return false;
  final typed = romajiToHiragana(normalizeKanaAnswer(input), finalize: true);
  return typed.isNotEmpty && typed == expected;
}
