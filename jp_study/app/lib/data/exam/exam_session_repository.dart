import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../progress_db/progress_database.dart';
import 'exam_data.dart';
import 'exam_draft.dart';
import 'exam_engine.dart';

abstract final class ExamSessionStatus {
  static const inProgress = 'in_progress';
  static const submitted = 'submitted';
  static const abandoned = 'abandoned';
}

/// Số lần thi + điểm cao nhất của một đề.
class ExamStats {
  const ExamStats({required this.attempts, required this.bestScore});

  final int attempts;
  final int? bestScore;
}

/// Nháp (`exam_sessions`) và lịch sử (`exam_attempts`) trong `progress.db`.
class ExamSessionRepository {
  ExamSessionRepository({required this.progress, required this.clock});

  final ProgressDatabase progress;
  final Clock clock;

  Future<ExamSessionRow?> inProgress(String examUid) =>
      (progress.select(progress.examSessions)
            ..where((t) => t.examUid.equals(examUid) & t.status.equals(ExamSessionStatus.inProgress))
            ..orderBy([(t) => OrderingTerm.desc(t.id)])
            ..limit(1))
          .getSingleOrNull();

  Future<ExamSessionRow?> session(int id) =>
      (progress.select(progress.examSessions)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Phiên đang làm của mọi đề (theo `exam_uid`).
  Stream<Map<String, ExamSessionRow>> watchInProgress() {
    final q = progress.select(progress.examSessions)..where((t) => t.status.equals(ExamSessionStatus.inProgress));
    return q.watch().map((rows) => {for (final r in rows) r.examUid: r});
  }

  /// Tạo phiên mới; mọi phiên `in_progress` cũ của đề bị đặt `abandoned` (mỗi đề tối đa 1 phiên đang làm).
  Future<int> create(String examUid, ExamMode mode, ExamDraft draft) => progress.transaction(() async {
    await _abandonOpen(examUid);
    return progress
        .into(progress.examSessions)
        .insert(
          ExamSessionsCompanion.insert(
            examUid: examUid,
            mode: mode.dbValue,
            currentSectionId: Value(draft.currentSectionId),
            sectionStartedAtJson: Value(draft.sectionStartedAtJson),
            answersJson: Value(draft.answersJson),
            flagsJson: Value(draft.flagsJson),
            status: const Value(ExamSessionStatus.inProgress),
            updatedAt: clock.nowMs(),
          ),
        );
  });

  Future<void> _abandonOpen(String examUid) =>
      (progress.update(
        progress.examSessions,
      )..where((t) => t.examUid.equals(examUid) & t.status.equals(ExamSessionStatus.inProgress))).write(
        ExamSessionsCompanion(status: const Value(ExamSessionStatus.abandoned), updatedAt: Value(clock.nowMs())),
      );

  /// Lưu nháp; không ghi đè phiên đã nộp/bỏ.
  Future<void> saveDraft(int sessionId, ExamDraft draft) =>
      (progress.update(
        progress.examSessions,
      )..where((t) => t.id.equals(sessionId) & t.status.equals(ExamSessionStatus.inProgress))).write(
        ExamSessionsCompanion(
          currentSectionId: Value(draft.currentSectionId),
          sectionStartedAtJson: Value(draft.sectionStartedAtJson),
          answersJson: Value(draft.answersJson),
          flagsJson: Value(draft.flagsJson),
          updatedAt: Value(clock.nowMs()),
        ),
      );

  Future<void> abandon(int sessionId) => (progress.update(progress.examSessions)..where((t) => t.id.equals(sessionId)))
      .write(ExamSessionsCompanion(status: const Value(ExamSessionStatus.abandoned), updatedAt: Value(clock.nowMs())));

  static ExamDraft draftOf(ExamSessionRow r) => ExamDraft.fromColumns(
    currentSectionId: r.currentSectionId,
    sectionStartedAtJson: r.sectionStartedAtJson,
    answersJson: r.answersJson,
    flagsJson: r.flagsJson,
  );

  /// Ghi `exam_attempts` và đặt phiên `submitted` trong 1 transaction; trả id lần thi.
  Future<int> submit(int sessionId, String examUid, ExamSubmission s) => progress.transaction(() async {
    final id = await progress
        .into(progress.examAttempts)
        .insert(
          ExamAttemptsCompanion.insert(
            examUid: examUid,
            mode: s.mode.dbValue,
            answersJson: jsonEncode(s.answers),
            groupScoresJson: jsonEncode(s.result.groupScores),
            totalScore: s.result.total,
            isPassed: s.result.passed,
            failedGroupsJson: Value(jsonEncode([for (final g in s.result.failedGroups) g.id])),
            durationSec: s.durationSec,
            takenAt: clock.nowMs(),
          ),
        );
    await (progress.update(progress.examSessions)..where((t) => t.id.equals(sessionId))).write(
      ExamSessionsCompanion(status: const Value(ExamSessionStatus.submitted), updatedAt: Value(clock.nowMs())),
    );
    return id;
  });

  Future<ExamAttemptRow?> attempt(int id) =>
      (progress.select(progress.examAttempts)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Các lần thi của đề, mới nhất trước.
  Future<List<ExamAttemptRow>> attempts(String examUid) =>
      (progress.select(progress.examAttempts)
            ..where((t) => t.examUid.equals(examUid))
            ..orderBy([(t) => OrderingTerm.desc(t.takenAt), (t) => OrderingTerm.desc(t.id)]))
          .get();

  /// Số lần thi + điểm cao nhất theo `exam_uid`; phát lại khi có lần thi mới.
  Stream<Map<String, ExamStats>> watchStats() {
    final t = progress.examAttempts;
    final cnt = t.id.count(), best = t.totalScore.max();
    final q = progress.selectOnly(t)
      ..addColumns([t.examUid, cnt, best])
      ..groupBy([t.examUid]);
    return q.watch().map(
      (rows) => {
        for (final r in rows) r.read(t.examUid)!: ExamStats(attempts: r.read(cnt) ?? 0, bestScore: r.read(best)),
      },
    );
  }

  static Map<String, Object?> answersOf(ExamAttemptRow r) {
    try {
      final v = jsonDecode(r.answersJson);
      return v is Map
          ? {
              for (final e in v.entries)
                if (e.key is String && (e.value is int || e.value is List)) e.key as String: e.value,
            }
          : const {};
    } on FormatException {
      return const {};
    }
  }
}
