import 'dart:math';

import 'package:jpack_core/jpack_core.dart';

import '../content/content_repository.dart';
import '../games/conj_question.dart';
import '../progress_db/progress_database.dart';
import '../quiz/quiz_generator.dart';

/// Dựng lại câu hỏi của một dòng Sổ lỗi sai: câu của gói lấy từ `content.db`,
/// câu quiz và câu chia thể (`conj:<vocab_uid>:<form>`, M9.4) sinh lại từ mục gốc (đáp án nhiễu chọn lại).
class MistakeQuestionResolver {
  MistakeQuestionResolver(this._content, {Random? random})
    : _random = random ?? Random(),
      _generator = QuizGenerator(random);

  final ContentRepository _content;
  final QuizGenerator _generator;
  final Random _random;

  /// `null` = nội dung không còn (gói bị xoá/tắt, hoặc mục không còn đủ dữ liệu để sinh câu).
  Future<Question?> resolve(MistakeRow row) async {
    final conj = parseConjQuestionUid(row.questionUid);
    if (conj != null) return _conjQuestion(conj.vocabUid, conj.form);
    final quiz = parseQuizQuestionUid(row.questionUid);
    if (quiz == null) return _content.question(row.questionUid);
    final pool = await _content.quizItems();
    for (final item in pool) {
      if (item.uid != quiz.itemUid) continue;
      return _generator.rebuild(item, [
        for (final i in pool)
          if (i.packId == item.packId) i,
      ], quiz.kind);
    }
    return null;
  }

  /// Câu chia thể dựng lại từ từ vựng gốc; `null` khi từ không còn (gói tắt/xoá) hoặc không chia được thể đó.
  Future<Question?> _conjQuestion(String vocabUid, ConjForm form) async {
    final v = await _content.vocab(vocabUid);
    if (v == null) return null;
    final w = ConjWord.tryCreate(vocabUid: vocabUid, word: v.row.word, meaning: v.row.meaningVi, pos: v.row.pos);
    return w == null ? null : buildConjQuestion(w, form, random: _random);
  }
}
