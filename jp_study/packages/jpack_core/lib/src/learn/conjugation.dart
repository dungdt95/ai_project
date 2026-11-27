import 'godan_table.dart';

/// Nhóm từ dùng để chia thể (M9.3).
enum WordClass {
  godan,
  ichidan,
  suru,
  kuru,
  adjI,
  adjNa;

  bool get isVerb => index <= WordClass.kuru.index;
}

/// Các thể chia. Động từ: 10 thể đầu; tính từ: 5 thể sau. [id] dùng trong uid `conj:<vocab_uid>:<id>`.
enum ConjForm {
  masu('masu', 'Thể ます'),
  masuNeg('masu_neg', 'Thể ません'),
  te('te', 'Thể て'),
  ta('ta', 'Thể た'),
  nai('nai', 'Thể ない'),
  potential('potential', 'Thể khả năng'),
  volitional('volitional', 'Thể ý chí'),
  ba('ba', 'Thể điều kiện ば'),
  passive('passive', 'Thể bị động'),
  causative('causative', 'Thể sai khiến'),
  adjNegative('adj_negative', 'Phủ định'),
  adjPast('adj_past', 'Quá khứ'),
  adjPastNegative('adj_past_negative', 'Quá khứ phủ định'),
  adjTe('adj_te', 'Thể て (nối câu)'),
  adjAdverb('adj_adverb', 'Trạng từ');

  const ConjForm(this.id, this.label);

  final String id, label;

  bool get isVerb => index <= ConjForm.causative.index;

  static ConjForm? fromId(String id) {
    for (final f in values) {
      if (f.id == id) return f;
    }
    return null;
  }

  static final verbForms = [
    for (final f in values)
      if (f.isVerb) f,
  ];
  static final adjectiveForms = [
    for (final f in values)
      if (!f.isVerb) f,
  ];
}

/// Các thể áp dụng được cho nhóm [cls].
List<ConjForm> conjFormsFor(WordClass cls) => cls.isVerb ? ConjForm.verbForms : ConjForm.adjectiveForms;

/// Ánh xạ chuỗi `pos` của gói (`Động từ nhóm I/II/III`, `Tính từ -i`/`い`, `Tính từ -na`/`な`) sang [WordClass].
/// Nhóm III cần [word] để phân `する` / `来る`/`くる`; thiếu hoặc không khớp → `null` (không đoán).
WordClass? wordClassFromPos(String? pos, {String? word}) {
  if (pos == null) return null;
  final adj = RegExp(r'Tính từ\s*(-?\s*i|い|-?\s*na|な)(?![a-zA-Z])', caseSensitive: false).firstMatch(pos);
  if (adj != null) {
    final k = adj.group(1)!.toLowerCase().replaceAll(RegExp(r'[-\s]'), '');
    return (k == 'i' || k == 'い') ? WordClass.adjI : WordClass.adjNa;
  }
  final m = RegExp(r'Động từ\s*nhóm\s*(III|II|I)(?![IV])').firstMatch(pos);
  if (m == null) return null;
  switch (m.group(1)) {
    case 'I':
      return WordClass.godan;
    case 'II':
      return WordClass.ichidan;
    default:
      if (word == null) return null;
      if (word.endsWith('する')) return WordClass.suru;
      if (word.endsWith('来る') || word.endsWith('くる')) return WordClass.kuru;
      return null;
  }
}

/// Động từ 行く (và hợp chất): て/た là `って/った`, không phải `いて/いた`.
bool _isIku(String w) => w.endsWith('行く') || w == 'いく' || w.endsWith('ていく') || w.endsWith('でいく');

bool _isIi(String w) => w == 'いい' || w.endsWith('かっこいい');

/// Chia [word] (thể từ điển, giữ nguyên chữ Hán, chỉ đổi okurigana) sang [form].
/// `null` khi [form] không áp dụng cho [cls] (vd ある không có thể khả năng) hoặc [word] không đúng dạng của [cls].
String? conjugate(String word, WordClass cls, ConjForm form) {
  if (word.isEmpty || form.isVerb != cls.isVerb) return null;
  return switch (cls) {
    WordClass.godan => _godan(word, form),
    WordClass.ichidan => _ichidan(word, form, strict: true),
    WordClass.suru => _suru(word, form),
    WordClass.kuru => _kuru(word, form),
    WordClass.adjI => _adjI(word, form, regular: false),
    WordClass.adjNa => _adjNa(word, form),
  };
}

String _chop(String w, [int n = 1]) => w.substring(0, w.length - n);

String? _godan(String w, ConjForm f) {
  final last = w[w.length - 1];
  final row = godanRows[last];
  if (row == null || w.length < 2) return null;
  final stem = _chop(w);
  final (a, i, e, o) = row;
  if (w == 'ある') {
    // ある: phủ định là ない; không có thể khả năng/bị động/sai khiến.
    if (f == ConjForm.nai) return 'ない';
    if (f == ConjForm.potential || f == ConjForm.passive || f == ConjForm.causative) return null;
  }
  switch (f) {
    case ConjForm.masu:
      return '$stem$iます';
    case ConjForm.masuNeg:
      return '$stem$iません';
    case ConjForm.nai:
      return '$stem$aない';
    case ConjForm.potential:
      return '$stem$eる';
    case ConjForm.volitional:
      return '$stem$oう';
    case ConjForm.ba:
      return '$stem$eば';
    case ConjForm.passive:
      return '$stem$aれる';
    case ConjForm.causative:
      return '$stem$aせる';
    case ConjForm.te || ConjForm.ta:
      final (onbin, voiced) = _isIku(w) ? ('っ', false) : godanOnbin[last]!;
      final end = f == ConjForm.te ? (voiced ? 'で' : 'て') : (voiced ? 'だ' : 'た');
      return '$stem$onbin$end';
    default:
      return null;
  }
}

String? _ichidan(String w, ConjForm f, {required bool strict}) {
  if (w.length < 2 || (strict && !w.endsWith('る'))) return null;
  final stem = _chop(w);
  return switch (f) {
    ConjForm.masu => '$stemます',
    ConjForm.masuNeg => '$stemません',
    ConjForm.te => '$stemて',
    ConjForm.ta => '$stemた',
    ConjForm.nai => '$stemない',
    ConjForm.potential || ConjForm.passive => '$stemられる',
    ConjForm.volitional => '$stemよう',
    ConjForm.ba => '$stemれば',
    ConjForm.causative => '$stemさせる',
    _ => null,
  };
}

String? _suru(String w, ConjForm f) {
  if (!w.endsWith('する')) return null;
  final p = _chop(w, 2);
  return switch (f) {
    ConjForm.masu => '$pします',
    ConjForm.masuNeg => '$pしません',
    ConjForm.te => '$pして',
    ConjForm.ta => '$pした',
    ConjForm.nai => '$pしない',
    ConjForm.potential => '$pできる',
    ConjForm.volitional => '$pしよう',
    ConjForm.ba => '$pすれば',
    ConjForm.passive => '$pされる',
    ConjForm.causative => '$pさせる',
    _ => null,
  };
}

/// 来る viết Hán giữ nguyên `来`; viết kana `くる` đổi cả thân (き/こ/く).
String? _kuru(String w, ConjForm f) {
  final kanji = w.endsWith('来る');
  if (!kanji && !w.endsWith('くる')) return null;
  // Hán: p gồm cả `来` nên ghép thẳng okurigana; kana: p là phần trước く.
  final p = _chop(w, kanji ? 1 : 2);
  String k(String kana) => kanji ? '' : kana;
  return switch (f) {
    ConjForm.masu => '$p${k('き')}ます',
    ConjForm.masuNeg => '$p${k('き')}ません',
    ConjForm.te => '$p${k('き')}て',
    ConjForm.ta => '$p${k('き')}た',
    ConjForm.nai => '$p${k('こ')}ない',
    ConjForm.potential || ConjForm.passive => '$p${k('こ')}られる',
    ConjForm.volitional => '$p${k('こ')}よう',
    ConjForm.ba => '$p${k('く')}れば',
    ConjForm.causative => '$p${k('こ')}させる',
    _ => null,
  };
}

String? _adjI(String w, ConjForm f, {required bool regular}) {
  if (w.length < 2 || !w.endsWith('い')) return null;
  // いい → よ-; regular = true bỏ ngoại lệ (dùng sinh đáp án nhiễu).
  final stem = !regular && _isIi(w) ? '${_chop(w, 2)}よ' : _chop(w);
  return switch (f) {
    ConjForm.adjNegative => '$stemくない',
    ConjForm.adjPast => '$stemかった',
    ConjForm.adjPastNegative => '$stemくなかった',
    ConjForm.adjTe => '$stemくて',
    ConjForm.adjAdverb => '$stemく',
    _ => null,
  };
}

/// Tính từ な: [w] là thể từ điển bỏ な (静か, 好き); nếu có な cuối thì bỏ.
String? _adjNa(String w, ConjForm f) {
  final base = w.length > 1 && w.endsWith('な') ? _chop(w) : w;
  return switch (f) {
    ConjForm.adjNegative => '$baseじゃない',
    ConjForm.adjPast => '$baseだった',
    ConjForm.adjPastNegative => '$baseじゃなかった',
    ConjForm.adjTe => '$baseで',
    ConjForm.adjAdverb => '$baseに',
    _ => null,
  };
}

/// Chia "lỏng" theo quy tắc của [cls] mà không kiểm đuôi — chỉ để sinh đáp án nhiễu (áp nhầm nhóm).
String? looseConjugate(String word, WordClass cls, ConjForm form) {
  if (word.length < 2 || form.isVerb != cls.isVerb) return null;
  return switch (cls) {
    WordClass.godan => _godan(word, form),
    WordClass.ichidan => _ichidan(word, form, strict: false),
    WordClass.adjI => _adjI(word, form, regular: true),
    _ => conjugate(word, cls, form),
  };
}
