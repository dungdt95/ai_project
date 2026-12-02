import '../content/content_repository.dart';
import '../mistakes/mistake_repository.dart';
import '../srs/srs_repository.dart';
import 'exam_data.dart';
import 'exam_grader.dart';

/// Việc sau khi nộp bài: ghi câu sai vào Sổ lỗi sai và đẩy kiến thức liên quan sang ôn tập.
class ExamReviewService {
  ExamReviewService({required this.mistakes, required this.content, required this.srs});

  final MistakeRepository mistakes;
  final ContentRepository content;
  final SrsRepository srs;

  /// Mọi câu sai (kể cả bỏ trống) -> `mistake_bank` (source = exam). Trả số câu đã ghi.
  Future<int> recordMistakes(ExamData data, Map<String, Object?> answers) async {
    final wrong = ExamGrader.wrongQuestions(data, answers);
    for (final q in wrong) {
      await mistakes.recordWrong(questionUid: q.uid, source: MistakeSource.exam, itemUids: q.linkedUids);
    }
    return wrong.length;
  }

  /// `linked_uids` của các câu sai -> thẻ SRS (không trùng, bỏ mục không còn). Trả số thẻ thêm mới.
  Future<int> pushWrongToReview(ExamData data, Map<String, Object?> answers) async {
    final uids = <String>{for (final q in ExamGrader.wrongQuestions(data, answers)) ...q.linkedUids};
    final types = await content.itemTypesOf(uids);
    return srs.addCards([for (final e in types.entries) (uid: e.key, type: e.value)]);
  }
}
