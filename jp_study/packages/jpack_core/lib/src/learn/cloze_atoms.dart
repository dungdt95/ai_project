import '../ruby/ruby.dart';

/// Đơn vị nhỏ nhất khi che chữ: 1 ký tự thường, hoặc nguyên một cụm ruby `{漢字|かな}` (không được cắt đôi).
class ClozeAtom {
  const ClozeAtom(this.text, [this.ruby]);

  final String text;
  final String? ruby;

  bool get isPlain => ruby == null;

  /// Cách đọc (kana): phần ruby nếu có, không thì chính ký tự.
  String get reading => ruby ?? text;

  String get serialized => ruby == null ? text : '{$text|$ruby}';
}

/// Tách chuỗi ruby thành các atom. `null` nếu sai cú pháp ruby.
List<ClozeAtom>? atomize(String rubyJp) {
  final segments = tryParseRuby(rubyJp);
  if (segments == null) return null;
  final out = <ClozeAtom>[];
  for (final s in segments) {
    if (s.hasRuby) {
      out.add(ClozeAtom(s.text, s.ruby));
    } else {
      for (final r in s.text.runes) {
        out.add(ClozeAtom(String.fromCharCode(r)));
      }
    }
  }
  return out;
}

String serializeAtoms(Iterable<ClozeAtom> atoms) => atoms.map((a) => a.serialized).join();

/// Katakana → hiragana (giữ nguyên ký tự khác, kể cả `ー`).
String katakanaToHiragana(String s) {
  final b = StringBuffer();
  for (final c in s.runes) {
    b.writeCharCode(c >= 0x30A1 && c <= 0x30F6 ? c - 0x60 : c);
  }
  return b.toString();
}

/// Kết quả che chữ: `before` + [chỗ trống] + `after`; cả 3 phần vẫn là chuỗi ruby hợp lệ.
class ClozeResult {
  const ClozeResult({required this.before, required this.answer, required this.after});

  final String before, answer, after;

  /// Đáp án không ruby (chữ gốc).
  String get answerText => stripRuby(answer);

  /// Đáp án đọc bằng kana.
  String get answerReading => toKana(answer);

  /// Câu đầy đủ (ruby nguyên vẹn).
  String get full => '$before$answer$after';

  @override
  bool operator ==(Object other) =>
      other is ClozeResult && other.before == before && other.answer == answer && other.after == after;

  @override
  int get hashCode => Object.hash(before, answer, after);

  @override
  String toString() => 'ClozeResult($before[$answer]$after)';
}

/// Dựng kết quả từ khoảng atom `[start, end)`.
ClozeResult clozeFromRange(List<ClozeAtom> atoms, int start, int end) => ClozeResult(
  before: serializeAtoms(atoms.take(start)),
  answer: serializeAtoms(atoms.skip(start).take(end - start)),
  after: serializeAtoms(atoms.skip(end)),
);

/// Từ vị trí [start], ghép [key] của các atom liên tiếp cho tới khi bằng đúng [target]. Trả chỉ số kết thúc
/// (không gồm) hoặc `null`. Ranh giới phải trùng ranh giới atom nên không cắt đôi ruby.
int? matchKeyAt(List<ClozeAtom> atoms, int start, String target, String Function(ClozeAtom) key) {
  if (target.isEmpty) return null;
  final acc = StringBuffer();
  var len = 0;
  var i = start;
  while (len < target.length && i < atoms.length) {
    acc.write(key(atoms[i]));
    len = acc.length;
    if (!target.startsWith(acc.toString())) return null;
    i++;
  }
  return acc.toString() == target ? i : null;
}

/// Khoảng atom `[start, end)` đầu tiên có [key] ghép lại bằng [target].
(int, int)? findFirst(List<ClozeAtom> atoms, String target, String Function(ClozeAtom) key) {
  for (var i = 0; i < atoms.length; i++) {
    final end = matchKeyAt(atoms, i, target, key);
    if (end != null) return (i, end);
  }
  return null;
}
