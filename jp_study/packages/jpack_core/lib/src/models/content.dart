import '../errors.dart';
import '../json_obj.dart';
import 'grammar_extras.dart';

/// Câu ví dụ (từ vựng/ngữ pháp). `jp` có thể chứa ruby `{漢字|かな}`.
class Example {
  const Example({required this.jp, required this.vi, this.audioRef, this.highlight});

  final String jp, vi;
  final String? audioRef;

  /// Cụm cần tô/che (tuỳ chọn, M10): phải là chuỗi con của `jp` đã bỏ ruby.
  final String? highlight;

  static Example read(JsonObj r) => Example(
        jp: r.str('jp'),
        vi: r.str('vi'),
        audioRef: r.strOrNull('audio_ref'),
        highlight: r.strOrNull('highlight'),
      );

  Map<String, Object?> toJson() => {
        'jp': jp,
        'vi': vi,
        if (audioRef != null) 'audio_ref': audioRef,
        if (highlight != null) 'highlight': highlight,
      };
}

JsonObj _root(Map<String, Object?> json, String file, String path, ErrorSink? sink) =>
    JsonObj(json, file, path, sink ?? ErrorSink(throwOnFirst: true));

class Lesson {
  const Lesson({required this.uid, required this.title, required this.orderIndex});

  final String uid, title;
  final int orderIndex;

  static Lesson read(JsonObj r) =>
      Lesson(uid: r.str('uid'), title: r.str('title'), orderIndex: r.integer('order_index'));

  factory Lesson.fromJson(Map<String, Object?> json,
          {String file = 'data/lessons.json', String path = '', ErrorSink? sink}) =>
      read(_root(json, file, path, sink));

  Map<String, Object?> toJson() => {'uid': uid, 'title': title, 'order_index': orderIndex};
}

class Vocab {
  const Vocab({
    required this.uid,
    required this.lessonUid,
    required this.word,
    required this.reading,
    required this.pitch,
    required this.hanViet,
    required this.meaningVi,
    required this.pos,
    required this.audioRef,
    required this.examples,
  });

  final String uid, word, reading, meaningVi;
  final String? lessonUid, hanViet, pos, audioRef;
  final int? pitch;
  final List<Example> examples;

  static Vocab read(JsonObj r) => Vocab(
        uid: r.str('uid'),
        lessonUid: r.strOrNull('lesson_uid'),
        word: r.str('word'),
        reading: r.str('reading'),
        pitch: r.intOrNull('pitch'),
        hanViet: r.strOrNull('han_viet'),
        meaningVi: r.str('meaning_vi'),
        pos: r.strOrNull('pos'),
        audioRef: r.strOrNull('audio_ref'),
        examples: r.objList('examples').map(Example.read).toList(),
      );

  factory Vocab.fromJson(Map<String, Object?> json,
          {String file = 'data/vocab.json', String path = '', ErrorSink? sink}) =>
      read(_root(json, file, path, sink));

  Map<String, Object?> toJson() => {
        'uid': uid,
        'lesson_uid': lessonUid,
        'word': word,
        'reading': reading,
        'pitch': pitch,
        'han_viet': hanViet,
        'meaning_vi': meaningVi,
        'pos': pos,
        'audio_ref': audioRef,
        'examples': examples.map((e) => e.toJson()).toList(),
      };
}

class Kanji {
  const Kanji({
    required this.uid,
    required this.lessonUid,
    required this.character,
    required this.hanViet,
    required this.onyomi,
    required this.kunyomi,
    required this.strokes,
    required this.radicals,
    required this.meaningVi,
    required this.mnemonicVi,
    required this.svgRef,
  });

  final String uid, character, meaningVi;
  final String? lessonUid, hanViet, mnemonicVi, svgRef;
  final List<String> onyomi, kunyomi, radicals;
  final int? strokes;

  static Kanji read(JsonObj r) => Kanji(
        uid: r.str('uid'),
        lessonUid: r.strOrNull('lesson_uid'),
        character: r.str('character'),
        hanViet: r.strOrNull('han_viet'),
        onyomi: r.strList('onyomi'),
        kunyomi: r.strList('kunyomi'),
        strokes: r.intOrNull('strokes'),
        radicals: r.strList('radicals'),
        meaningVi: r.str('meaning_vi'),
        mnemonicVi: r.strOrNull('mnemonic_vi'),
        svgRef: r.strOrNull('svg_ref'),
      );

  factory Kanji.fromJson(Map<String, Object?> json,
          {String file = 'data/kanji.json', String path = '', ErrorSink? sink}) =>
      read(_root(json, file, path, sink));

  Map<String, Object?> toJson() => {
        'uid': uid,
        'lesson_uid': lessonUid,
        'character': character,
        'han_viet': hanViet,
        'onyomi': onyomi,
        'kunyomi': kunyomi,
        'strokes': strokes,
        'radicals': radicals,
        'meaning_vi': meaningVi,
        'mnemonic_vi': mnemonicVi,
        'svg_ref': svgRef,
      };
}

class Grammar {
  const Grammar({
    required this.uid,
    required this.lessonUid,
    required this.pattern,
    required this.structure,
    required this.meaningVi,
    required this.usageNotes,
    required this.compareNotes,
    required this.examples,
    this.extras,
  });

  final String uid, pattern, meaningVi;
  final String? lessonUid, structure, usageNotes, compareNotes;
  final List<Example> examples;

  /// Trường mở rộng M10 (hội thoại, biến đổi, lỗi hay gặp, mini drill); `null` với gói cũ.
  final GrammarExtras? extras;

  static Grammar read(JsonObj r) => Grammar(
        uid: r.str('uid'),
        lessonUid: r.strOrNull('lesson_uid'),
        pattern: r.str('pattern'),
        structure: r.strOrNull('structure'),
        meaningVi: r.str('meaning_vi'),
        usageNotes: r.strOrNull('usage_notes'),
        compareNotes: r.strOrNull('compare_notes'),
        examples: r.objList('examples').map(Example.read).toList(),
        extras: GrammarExtras.read(r),
      );

  factory Grammar.fromJson(Map<String, Object?> json,
          {String file = 'data/grammar.json', String path = '', ErrorSink? sink}) =>
      read(_root(json, file, path, sink));

  Map<String, Object?> toJson() => {
        'uid': uid,
        'lesson_uid': lessonUid,
        'pattern': pattern,
        'structure': structure,
        'meaning_vi': meaningVi,
        'usage_notes': usageNotes,
        'compare_notes': compareNotes,
        'examples': examples.map((e) => e.toJson()).toList(),
        if (extras != null) ...extras!.toJson(),
      };
}
