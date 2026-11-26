import 'package:jpack_core/jpack_core.dart';

/// Chế độ làm bài: Thi thật (đồng hồ chặt, nghe 1 lần) hoặc Luyện tập (tự do).
enum ExamMode {
  strict('strict', 'Thi thật'),
  practice('practice', 'Luyện tập');

  const ExamMode(this.dbValue, this.label);

  final String dbValue, label;

  static ExamMode parse(String? v) =>
      ExamMode.values.firstWhere((m) => m.dbValue == v, orElse: () => ExamMode.practice);
}

/// Toàn bộ nội dung một đề để thi/xem lại: đề, câu hỏi (đã sắp theo phần thi), đoạn văn.
class ExamData {
  ExamData({
    required this.exam,
    required this.packId,
    required this.mediaDir,
    required Iterable<Question> questions,
    required Iterable<Passage> passages,
  }) : sections = ([...exam.sections]..sort((a, b) => a.orderIndex.compareTo(b.orderIndex))),
       questions = List.unmodifiable(questions),
       passages = {for (final p in passages) p.uid: p} {
    _byUid = {for (final q in this.questions) q.uid: q};
  }

  final Exam exam;
  final String packId;

  /// Thư mục gói (tên trong `packs/`) để ghép đường dẫn audio/ảnh.
  final String mediaDir;

  /// Phần thi theo `order_index`.
  final List<ExamSection> sections;

  /// Câu hỏi của đề, sắp theo phần thi → mondai → order_index.
  final List<Question> questions;
  final Map<String, Passage> passages;
  late final Map<String, Question> _byUid;

  Question? question(String uid) => _byUid[uid];

  ExamSection? section(String id) {
    for (final s in sections) {
      if (s.id == id) return s;
    }
    return null;
  }

  List<Question> questionsOf(String sectionId) => [
    for (final q in questions)
      if (q.sectionId == sectionId) q,
  ];

  /// Thời lượng phần thi (Thi thật).
  Duration durationOf(ExamSection s) => Duration(minutes: s.durationMinutes);
}
