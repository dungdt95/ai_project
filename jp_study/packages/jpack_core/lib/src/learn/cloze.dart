import 'cloze_atoms.dart';

export 'cloze_atoms.dart' show ClozeResult;

enum _WordClass { ichidan, godan, suru, kuru, adjI }

/// Hiragana hàng "u" → (a, i, e, o) của gốc động từ nhóm I.
const _godanRows = <String, (String, String, String, String)>{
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
const _godanOnbin = <String, (String, bool)>{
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

const _polite = ['ませんでした', 'ました', 'ません', 'ましょう', 'ます'];

_WordClass? _classify(String word, String? pos) {
  if (pos == null || word.isEmpty) return null;
  if (RegExp(r'Tính từ\s*(-i|い)').hasMatch(pos) && word.endsWith('い')) return _WordClass.adjI;
  final m = RegExp(r'nhóm\s*(III|II|I)\b').firstMatch(pos);
  if (m == null) return null;
  switch (m.group(1)) {
    case 'II':
      return word.endsWith('る') ? _WordClass.ichidan : null;
    case 'III':
      if (word.endsWith('する') && word.length > 2) return _WordClass.suru;
      if (word.endsWith('来る')) return _WordClass.kuru;
      return null;
    default:
      return _godanRows.containsKey(word[word.length - 1]) ? _WordClass.godan : null;
  }
}

// Alternation của RegExp lấy nhánh đầu khớp, nên xếp nhánh dài trước.
RegExp _endingRe(List<String> parts) {
  final sorted = parts.where((s) => s.isNotEmpty).toList()..sort((a, b) => b.length.compareTo(a.length));
  return RegExp('^(?:${sorted.join('|')})');
}

/// Gốc từ (không đổi khi chia), phần cuối bị cắt khỏi cách đọc, và biểu thức đuôi đã chia.
class _Inflection {
  const _Inflection(this.stem, this.cut, this.ending);

  final String stem, cut;
  final RegExp ending;
}

_Inflection _inflection(String word, _WordClass cls) {
  String chop(int n) => word.substring(0, word.length - n);
  switch (cls) {
    case _WordClass.ichidan:
      return _Inflection(
        chop(1),
        'る',
        _endingRe([..._polite, 'なかった', 'なくて', 'ない', 'させる', 'られる', 'たい', 'たく', 'ている', 'て', 'た', 'れば', 'よう', 'ろ', 'る']),
      );
    case _WordClass.kuru:
      return _Inflection(
        chop(1),
        'る',
        _endingRe([..._polite, 'なかった', 'ない', 'たい', 'られる', 'て', 'た', 'れば', 'よう', 'い', 'る']),
      );
    case _WordClass.suru:
      return _Inflection(
        chop(2),
        'する',
        _endingRe([
          for (final p in _polite) 'し$p',
          'しなかった',
          'しなくて',
          'しない',
          'したい',
          'している',
          'して',
          'した',
          'すれば',
          'しよう',
          'される',
          'させる',
          'できる',
          'する',
          'しろ',
        ]),
      );
    case _WordClass.adjI:
      return _Inflection(chop(1), 'い', _endingRe(['くなかった', 'くない', 'かった', 'くて', 'ければ', 'くなる', 'く', 'い', 'さ', 'そう']));
    case _WordClass.godan:
      final last = word[word.length - 1];
      final (a, i, e, o) = _godanRows[last]!;
      final (onbin, voiced) = word.endsWith('行く') ? ('っ', false) : _godanOnbin[last]!;
      final te = voiced ? 'で' : 'て', ta = voiced ? 'だ' : 'た';
      return _Inflection(
        chop(1),
        last,
        _endingRe([
          for (final s in ['ない', 'なかった', 'なくて', 'れる', 'せる', 'ず']) '$a$s',
          for (final s in [..._polite, 'たい', 'たく', 'ながら', 'なさい']) '$i$s',
          '$eば',
          '$eる',
          '$oう',
          for (final s in [te, ta, '$taら', '$taり', '$teいる', '$teい']) '$onbin$s',
        ]),
      );
  }
}

/// Tìm cụm gốc + đuôi chia. [key] lấy chữ (surface) hoặc cách đọc của atom.
(int, int)? _findInflected(List<ClozeAtom> atoms, String stem, RegExp ending, String Function(ClozeAtom) key) {
  if (stem.isEmpty) return null;
  for (var i = 0; i < atoms.length; i++) {
    final stemEnd = matchKeyAt(atoms, i, stem, key);
    if (stemEnd == null) continue;
    // Đuôi chỉ lấy từ các atom thường (okurigana), dừng khi gặp ruby.
    final run = StringBuffer();
    for (var j = stemEnd; j < atoms.length && atoms[j].isPlain && run.length < 12; j++) {
      run.write(atoms[j].text);
    }
    final m = ending.firstMatch(run.toString());
    if (m != null) return (i, stemEnd + m.group(0)!.length);
  }
  return null;
}

bool _hasKanji(String s) => s.runes.any((c) => (c >= 0x4E00 && c <= 0x9FFF) || c == 0x3005);

/// Che từ [target] trong câu ruby [rubyJp]. Trả `null` nếu không tìm thấy (khi đó dùng lật thẻ).
///
/// Thứ tự khớp: (1) đúng chữ [target]; (2) động từ/tính từ -i đã chia: gốc + đuôi kana liền sau
/// (cần [pos] dạng `Động từ nhóm I/II/III`, `Tính từ -i`); (3) theo [reading] (kana, bỏ qua chữ Hán).
/// Phần che luôn nằm trọn trên ranh giới ruby và chỉ che lần xuất hiện đầu tiên.
ClozeResult? makeCloze(String rubyJp, {required String target, String? reading, String? pos}) {
  if (target.isEmpty) return null;
  final atoms = atomize(rubyJp);
  if (atoms == null || atoms.isEmpty) return null;
  String surface(ClozeAtom a) => a.text;
  String kana(ClozeAtom a) => katakanaToHiragana(a.reading);

  var hit = findFirst(atoms, target, surface);
  final cls = _classify(target, pos);
  final infl = cls == null ? null : _inflection(target, cls);
  if (hit == null && infl != null) {
    // Gốc toàn kana mà quá ngắn (vd `あ` của ある) sẽ khớp bừa → bỏ qua.
    if (_hasKanji(infl.stem) || infl.stem.length >= 2) hit = _findInflected(atoms, infl.stem, infl.ending, surface);
  }
  final r = reading == null ? null : katakanaToHiragana(reading);
  if (hit == null && r != null && r.length >= 2) {
    hit = findFirst(atoms, r, kana);
    if (hit == null && infl != null && cls != _WordClass.kuru && r.endsWith(infl.cut)) {
      final stemReading = r.substring(0, r.length - infl.cut.length);
      if (stemReading.length >= 2) hit = _findInflected(atoms, stemReading, infl.ending, kana);
    }
  }
  return hit == null ? null : clozeFromRange(atoms, hit.$1, hit.$2);
}
