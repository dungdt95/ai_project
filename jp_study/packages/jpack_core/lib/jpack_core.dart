/// Thư viện dùng chung (Dart thuần) cho app JP Study và jpack_builder.
library;

export 'src/errors.dart';
export 'src/io/entry_path.dart';
export 'src/io/pack_file_system.dart';
export 'src/models/content.dart';
export 'src/models/exam.dart';
export 'src/models/grammar_extras.dart';
export 'src/models/manifest.dart';
export 'src/models/question.dart';
export 'src/ruby/ruby.dart';
export 'src/ruby/ruby_lenient.dart';
export 'src/scoring/jlpt_standards.dart';
export 'src/scoring/scoring.dart';
export 'src/validate/exam_checks.dart' show examTotalMax;
export 'src/validate/pack_content.dart';
export 'src/validate/pack_validator.dart' show validatePack;
export 'src/learn/conjugation.dart' show ConjForm, WordClass, conjFormsFor, conjugate, looseConjugate, wordClassFromPos;
export 'src/learn/conjugation_distractors.dart' show conjugationDistractors;
export 'src/learn/stable_seed.dart' show stableSeed;
export 'src/learn/cloze.dart' show ClozeResult, makeCloze;
export 'src/learn/grammar_cloze.dart' show grammarPatternFragments, makeGrammarCloze;
export 'src/learn/grammar_highlight.dart' show HighlightRange, grammarHighlightRange, snapRangeToRuby;
export 'src/learn/grammar_drill.dart'
    show
        BuildAnswer,
        ClozeAnswer,
        DrillAnswer,
        SpotErrorAnswer,
        buildDisplayOrder,
        drillUid,
        parseDrillUid,
        scoreDrill,
        spotErrorOptions;
export 'src/learn/kana_input.dart' show isKanaAnswerCorrect, normalizeKanaAnswer, romajiToHiragana;
