import 'package:jpack_core/jpack_core.dart';

import 'exam_answers.dart';
import 'exam_data.dart';

/// Chấm đề bằng `jpack_core` `scoreExam` (§2.4). Câu không có đáp án = sai.
abstract final class ExamGrader {
  static ExamResult grade(ExamData data, Map<String, Object?> answers) => scoreExam(
    passTotal: data.exam.passTotal,
    groups: [for (final g in data.exam.scoreGroups) GroupSpec(id: g.id, title: g.title, max: g.max, cutoff: g.cutoff)],
    items: [
      for (final q in data.questions)
        if (q.scoreGroup != null)
          ScoredItem(scoreGroup: q.scoreGroup!, points: q.points, correct: ExamAnswers.isCorrect(q, answers[q.uid])),
    ],
  );

  /// Các câu sai (kể cả bỏ trống), theo thứ tự trong đề.
  static List<Question> wrongQuestions(ExamData data, Map<String, Object?> answers) => [
    for (final q in data.questions)
      if (!ExamAnswers.isCorrect(q, answers[q.uid])) q,
  ];
}
