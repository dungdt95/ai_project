import '../ruby/ruby.dart';
import 'cloze_atoms.dart';

/// Ký tự ngăn cách trong `pattern` (`～は～です`, `N1 は N2 です`, `～へ／に 行きます`): dấu ～ … / ngoặc,
/// khoảng trắng, chữ Latin/số (N, V, A, N1…) và dấu nối.
final _patternSeparators = RegExp(r'[～〜~…・･/／()（）\[\]［］「」『』\s　+＋,，、。.．:：;；!！?？A-Za-zＡ-Ｚａ-ｚ0-9０-９→⇒=＝\-]+');

/// Các mảnh kana/kanji của [pattern], dài trước, trùng thì giữ thứ tự xuất hiện.
List<String> grammarPatternFragments(String pattern) {
  final plain = tryParseRuby(pattern) == null ? pattern : stripRuby(pattern);
  final seen = <String>{};
  final frags = [
    for (final f in plain.split(_patternSeparators))
      if (f.isNotEmpty && seen.add(f)) f,
  ];
  // sort ổn định: Dart `List.sort` không đảm bảo ổn định nên gắn chỉ số.
  final indexed = [for (var i = 0; i < frags.length; i++) (i, frags[i])];
  indexed.sort((a, b) {
    final byLen = b.$2.length.compareTo(a.$2.length);
    return byLen != 0 ? byLen : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// Mảnh bắt đầu bằng て/た cũng được thử với で/だ (thể て/た của động từ nhóm I sau âm ん/い…): `てください` → `でください`.
Iterable<String> _variants(String frag) sync* {
  yield frag;
  if (frag.startsWith('て')) yield 'で${frag.substring(1)}';
  if (frag.startsWith('た')) yield 'だ${frag.substring(1)}';
}

/// Che mẫu ngữ pháp [pattern] trong câu ví dụ ruby [rubyJp] (heuristic, không có dữ liệu đánh dấu).
///
/// Lấy các mảnh của `pattern` (tách theo `～ … / ( )`, khoảng trắng, N/V/A), thử từ mảnh dài nhất tới ngắn nhất;
/// mảnh đầu tiên xuất hiện trong câu (đã bỏ ruby, khớp theo ranh giới ruby) được che, chỉ lần xuất hiện đầu tiên.
/// Không mảnh nào khớp → `null` (khi đó dùng lật thẻ).
ClozeResult? makeGrammarCloze(String rubyJp, {required String pattern}) {
  final atoms = atomize(rubyJp);
  if (atoms == null || atoms.isEmpty) return null;
  String surface(ClozeAtom a) => a.text;
  for (final frag in grammarPatternFragments(pattern)) {
    for (final v in _variants(frag)) {
      final hit = findFirst(atoms, v, surface);
      if (hit != null) return clozeFromRange(atoms, hit.$1, hit.$2);
    }
  }
  return null;
}
