import 'dart:math';

import 'conjugation.dart';
import 'godan_table.dart';
import 'stable_seed.dart';

/// Đáp án sai kiểu ら抜き: coi là cách nói chấp nhận được nên KHÔNG được dùng làm đáp án nhiễu.
String? _colloquial(String word, WordClass cls, ConjForm form) {
  if (form != ConjForm.potential) return null;
  if (cls == WordClass.ichidan && word.length >= 2) return '${word.substring(0, word.length - 1)}れる';
  if (cls == WordClass.kuru) {
    final c = conjugate(word, cls, form);
    return c?.replaceFirst('られる', 'れる');
  }
  return null;
}

/// 3 đáp án nhiễu cho [form] của [word], sinh từ lỗi áp nhầm quy tắc (nhầm nhóm I/II, nhầm âm tiện, quên bỏ い…).
/// Luôn khác nhau, khác đáp án đúng, tất định theo (word, cls, form). Không đủ lỗi quy tắc thì bù bằng các thể khác
/// của cùng từ. Trả danh sách rỗng nếu [word] không chia được theo [cls]/[form].
List<String> conjugationDistractors(String word, WordClass cls, ConjForm form) {
  final correct = conjugate(word, cls, form);
  if (correct == null) return const [];
  final seen = <String>{correct};
  final alt = _colloquial(word, cls, form);
  if (alt != null) seen.add(alt);
  final rule = <String>[];
  void add(List<String> into, String? c) {
    if (c != null && c.isNotEmpty && seen.add(c)) into.add(c);
  }

  if (cls.isVerb) {
    for (final other in const [WordClass.godan, WordClass.ichidan, WordClass.suru, WordClass.kuru]) {
      if (other != cls) add(rule, looseConjugate(word, other, form));
    }
    if (cls == WordClass.godan) _godanErrors(word, form, rule, add);
    if (cls == WordClass.ichidan) {
      // Quên bỏ る: 食べるます.
      final stem = word.substring(0, word.length - 1);
      if (correct.startsWith(stem)) add(rule, '$word${correct.substring(stem.length)}');
    }
    if (cls == WordClass.kuru && word.endsWith('くる')) _kuruKanaErrors(word, correct, rule, add);
  } else {
    _adjectiveErrors(word, cls, form, rule, add);
  }

  final rng = Random(stableSeed('$word|${cls.name}|${form.id}'));
  rule.shuffle(rng);
  final fallback = <String>[];
  for (final f in conjFormsFor(cls)) {
    if (f != form) add(fallback, conjugate(word, cls, f));
  }
  fallback.shuffle(rng);
  return [...rule, ...fallback].take(3).toList();
}

void _godanErrors(String w, ConjForm f, List<String> out, void Function(List<String>, String?) add) {
  final last = w[w.length - 1];
  final stem = w.substring(0, w.length - 1);
  final row = godanRows[last];
  if (row == null) return;
  if (f == ConjForm.te || f == ConjForm.ta) {
    // Nhầm âm tiện: って/んで/いて/いで/して.
    for (final (te, ta) in const [('って', 'った'), ('んで', 'んだ'), ('いて', 'いた'), ('いで', 'いだ'), ('して', 'した')]) {
      add(out, '$stem${f == ConjForm.te ? te : ta}');
    }
    return;
  }
  final (a, i, e, o) = row;
  final suffix = switch (f) {
    ConjForm.masu => 'ます',
    ConjForm.masuNeg => 'ません',
    ConjForm.nai => 'ない',
    ConjForm.potential => 'る',
    ConjForm.volitional => 'う',
    ConjForm.ba => 'ば',
    ConjForm.passive => 'れる',
    ConjForm.causative => 'せる',
    _ => null,
  };
  if (suffix == null) return;
  // Nhầm hàng (a/i/e/o) hoặc quên đổi đuôi (giữ nguyên chữ cuối).
  for (final r in [a, i, e, o, last]) {
    add(out, '$stem$r$suffix');
  }
}

/// 来る viết kana: nhầm giữa く/き/こ.
void _kuruKanaErrors(String w, String correct, List<String> out, void Function(List<String>, String?) add) {
  final p = w.substring(0, w.length - 2);
  final rest = correct.substring(p.length + 1);
  for (final k in const ['く', 'き', 'こ']) {
    add(out, '$p$k$rest');
  }
}

void _adjectiveErrors(String w, WordClass cls, ConjForm f, List<String> out, void Function(List<String>, String?) add) {
  if (cls == WordClass.adjI) {
    final regular = looseConjugate(w, cls, f);
    add(out, regular); // いい chia như tính từ thường.
    final stem = w.substring(0, w.length - 1);
    final suffix = regular?.substring(stem.length);
    if (suffix != null) add(out, '$w$suffix'); // quên bỏ い: 大きいくない.
    // Áp nhầm quy tắc tính từ な (có và không bỏ い).
    for (final base in [w, stem]) {
      add(out, conjugate(base, WordClass.adjNa, f));
    }
    final extra = switch (f) {
      ConjForm.adjNegative => ['$stemない', '$stemかない', '$stemいない'],
      ConjForm.adjPast => ['$stemくった', '$stemいかった', '$stemかたい'],
      ConjForm.adjPastNegative => ['$stemくないかった', '$stemかなかった', '$stemくなった'],
      ConjForm.adjTe => ['$stemいて', '$stemくって', '$stemくで'],
      ConjForm.adjAdverb => ['$stemに', '$stemくに', '$stemい'],
      _ => const <String>[],
    };
    for (final e in extra) {
      add(out, e);
    }
  } else {
    final base = w.length > 1 && w.endsWith('な') ? w.substring(0, w.length - 1) : w;
    // Áp nhầm quy tắc tính từ い cho tính từ な.
    add(out, looseConjugate('$baseい', WordClass.adjI, f)?.replaceFirst('$baseい', base));
    final extra = switch (f) {
      ConjForm.adjNegative => ['$baseくない', '$baseだない', '$baseなじゃない'],
      ConjForm.adjPast => ['$baseかった', '$baseなだった', '$baseだかった'],
      ConjForm.adjPastNegative => ['$baseくなかった', '$baseなじゃなかった', '$baseじゃないだった'],
      ConjForm.adjTe => ['$baseくて', '$baseなで', '$baseだて'],
      ConjForm.adjAdverb => ['$baseく', '$baseなに', '$baseで'],
      _ => const <String>[],
    };
    for (final e in extra) {
      add(out, e);
    }
  }
}
