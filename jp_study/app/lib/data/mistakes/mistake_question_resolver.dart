import 'dart:math';

import 'package:jpack_core/jpack_core.dart';

import '../content/content_repository.dart';
import '../progress_db/progress_database.dart';
import '../quiz/quiz_generator.dart';

/// Dựng lại câu hỏi của một dòng Sổ lỗi sai: câu của gói lấy từ `content.db`,
/// câu quiz sinh lại từ mục gốc (đáp án nhiễu chọn lại).
class MistakeQuestionResolver {
  MistakeQuestionResolver(this._content, {Random? random}) : _generator = QuizGenerator(random);

  final ContentRepository _content;
  final QuizGenerator _generator;

  /// `null` = nội dung không còn (gói bị xoá/tắt, hoặc mục không còn đủ dữ liệu để sinh câu).
  Future<Question?> resolve(MistakeRow row) async {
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
}
