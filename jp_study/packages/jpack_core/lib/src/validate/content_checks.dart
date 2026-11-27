import '../models/content.dart';
import '../ruby/ruby.dart';
import 'context.dart';
import 'grammar_extras_checks.dart';

const _vocabFile = 'data/vocab.json';
const _kanjiFile = 'data/kanji.json';
const _grammarFile = 'data/grammar.json';
const _lessonFile = 'data/lessons.json';

void checkLessons(ValidationContext c, List<Lesson> lessons) {
  for (var i = 0; i < lessons.length; i++) {
    c.registerUid(_lessonFile, '[$i].uid', lessons[i].uid);
  }
}

void _checkLessonUid(ValidationContext c, String file, String path, String? uid, Set<String> lessonUids) {
  if (uid != null && !lessonUids.contains(uid)) {
    c.error(file, path, 'lesson_uid "$uid" không tồn tại trong data/lessons.json');
  }
}

void _checkExamples(ValidationContext c, String file, String base, List<Example> examples) {
  for (var j = 0; j < examples.length; j++) {
    c.checkRuby(file, '$base.examples[$j].jp', examples[j].jp);
    c.checkRef(file, '$base.examples[$j].audio_ref', examples[j].audioRef, audioExtensions);
    checkHighlight(c, file, '$base.examples[$j].highlight', examples[j].highlight, examples[j].jp);
  }
}

void checkVocabs(ValidationContext c, List<Vocab> vocabs, Set<String> lessonUids) {
  for (var i = 0; i < vocabs.length; i++) {
    final v = vocabs[i];
    final b = '[$i]';
    c.registerUid(_vocabFile, '$b.uid', v.uid);
    _checkLessonUid(c, _vocabFile, '$b.lesson_uid', v.lessonUid, lessonUids);
    if (v.pitch != null && v.pitch! < 0) c.error(_vocabFile, '$b.pitch', 'pitch phải ≥ 0 hoặc null');
    if (v.reading.isNotEmpty && !isKanaOnly(v.reading)) {
      c.warn(_vocabFile, '$b.reading', 'cách đọc "${v.reading}" nên chỉ gồm hiragana/katakana/ー');
    }
    c.checkRef(_vocabFile, '$b.audio_ref', v.audioRef, audioExtensions);
    _checkExamples(c, _vocabFile, b, v.examples);
  }
}

void checkKanjis(ValidationContext c, List<Kanji> kanjis, Set<String> lessonUids) {
  for (var i = 0; i < kanjis.length; i++) {
    final k = kanjis[i];
    final b = '[$i]';
    c.registerUid(_kanjiFile, '$b.uid', k.uid);
    _checkLessonUid(c, _kanjiFile, '$b.lesson_uid', k.lessonUid, lessonUids);
    if (k.character.isNotEmpty && k.character.runes.length != 1) {
      c.error(_kanjiFile, '$b.character', 'phải đúng 1 ký tự Hán (nhận được "${k.character}")');
    }
    if (k.strokes != null && k.strokes! < 1) c.error(_kanjiFile, '$b.strokes', 'số nét phải ≥ 1');
    c.checkRef(_kanjiFile, '$b.svg_ref', k.svgRef, svgExtensions);
  }
}

void checkGrammars(ValidationContext c, List<Grammar> grammars, Set<String> lessonUids) {
  for (var i = 0; i < grammars.length; i++) {
    final g = grammars[i];
    final b = '[$i]';
    c.registerUid(_grammarFile, '$b.uid', g.uid);
    _checkLessonUid(c, _grammarFile, '$b.lesson_uid', g.lessonUid, lessonUids);
    _checkExamples(c, _grammarFile, b, g.examples);
    if (g.extras != null) checkGrammarExtras(c, _grammarFile, b, g.extras!);
  }
}
