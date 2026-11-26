import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:jpack_core/jpack_core.dart';

import '../content/content_repository.dart';
import '../content_db/content_database.dart';
import 'exam_data.dart';

/// Một đề trong danh sách (chưa nạp câu hỏi).
class ExamEntry {
  const ExamEntry({required this.exam, required this.packName, required this.questionCount});

  final Exam exam;
  final String packName;
  final int questionCount;

  String get uid => exam.uid;
  int get totalMinutes => exam.sections.fold(0, (a, s) => a + s.durationMinutes);
}

/// Đọc đề thi từ `content.db`. Chỉ trả đề của gói đang bật (DEV_RULES §2.4: widget không gọi Drift).
class ExamContentRepository {
  ExamContentRepository(this._db, this._content);

  final ContentDatabase _db;
  final ContentRepository _content;

  /// Đề của các gói đang bật, lọc theo cấp [level] (N5–N1); sắp theo cấp rồi tên.
  Future<List<ExamEntry>> exams({String? level}) async {
    final packs = {for (final p in await _content.enabledPacks()) p.packId: p};
    if (packs.isEmpty) return const [];
    final rows = await (_db.select(_db.exams)..where((t) => t.packId.isIn(packs.keys.toList()))).get();
    final counts = await _questionCounts(packs.keys.toList());
    final out = <ExamEntry>[];
    for (final r in rows) {
      final exam = _exam(r);
      if (exam == null || (level != null && exam.jlptLevel != level)) continue;
      out.add(ExamEntry(exam: exam, packName: packs[r.packId]!.name, questionCount: counts[r.uid] ?? 0));
    }
    out.sort((a, b) {
      final byLevel = (a.exam.jlptLevel ?? '').compareTo(b.exam.jlptLevel ?? '');
      return byLevel != 0 ? -byLevel : a.exam.title.compareTo(b.exam.title); // N5 trước, N1 sau
    });
    return out;
  }

  Future<Map<String, int>> _questionCounts(List<String> packIds) async {
    final cnt = _db.questions.uid.count();
    final q = _db.selectOnly(_db.questions)
      ..addColumns([_db.questions.examUid, cnt])
      ..where(_db.questions.packId.isIn(packIds) & _db.questions.examUid.isNotNull())
      ..groupBy([_db.questions.examUid]);
    return {for (final r in await q.get()) r.read(_db.questions.examUid)!: r.read(cnt) ?? 0};
  }

  /// Toàn bộ đề kèm câu hỏi/đoạn văn; `null` nếu đề không còn hoặc gói đang tắt.
  Future<ExamData?> examData(String examUid) async {
    final row = await (_db.select(_db.exams)..where((t) => t.uid.equals(examUid))).getSingleOrNull();
    if (row == null) return null;
    final pack = (await _content.enabledPacks()).where((p) => p.packId == row.packId).firstOrNull;
    final exam = _exam(row);
    if (pack == null || exam == null) return null;
    final qRows =
        await (_db.select(_db.questions)
              ..where((t) => t.examUid.equals(examUid))
              ..orderBy([(t) => OrderingTerm.asc(t.mondaiIndex), (t) => OrderingTerm.asc(t.orderIndex)]))
            .get();
    final questions = <Question>[];
    for (final r in qRows) {
      final q = _question(r);
      if (q != null) questions.add(q);
    }
    // Sắp theo thứ tự phần thi rồi mondai/order (sort ổn định giữ thứ tự mondai/order trong phần).
    final rank = {for (final s in exam.sections) s.id: s.orderIndex};
    final sorted = [...questions]
      ..sort((a, b) => (rank[a.sectionId] ?? 1 << 20).compareTo(rank[b.sectionId] ?? 1 << 20));
    final pRows = await (_db.select(_db.passages)..where((t) => t.examUid.equals(examUid))).get();
    return ExamData(
      exam: exam,
      packId: pack.packId,
      mediaDir: pack.mediaDir,
      questions: sorted,
      passages: [for (final p in pRows) Passage(uid: p.uid, examUid: p.examUid, textJp: p.textJp, textVi: p.textVi)],
    );
  }

  static Exam? _exam(ExamRow r) {
    try {
      return Exam.fromJson({
        'uid': r.uid,
        'title': r.title,
        'jlpt_level': r.jlptLevel,
        'pass_total': r.passTotal,
        'score_groups': jsonDecode(r.scoreGroupsJson),
        'sections': jsonDecode(r.sectionsJson),
      });
    } on Object {
      return null; // dữ liệu hỏng: bỏ đề này thay vì làm sập danh sách
    }
  }

  static Question? _question(QuestionRow r) {
    try {
      final json = jsonDecode(r.payloadJson);
      return json is Map<String, Object?> ? Question.fromJson(json) : null;
    } on Object {
      return null;
    }
  }
}
