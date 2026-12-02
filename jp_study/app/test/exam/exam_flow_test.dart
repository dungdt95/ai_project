import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/data/exam/exam_answers.dart';
import 'package:jpstudy/data/exam/exam_data.dart';
import 'package:jpstudy/data/exam/exam_engine.dart';
import 'package:jpstudy/data/exam/exam_session_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';

import '../support/pack_fixtures.dart';
import 'exam_test_support.dart';

/// Đề N3 giả: 3 nhóm 60/19, đỗ 95; mỗi nhóm 60 câu 1 điểm. Phần: vocab -> language, grammar_reading -> reading,
/// listening -> listening.
ExamData n3Exam() {
  Question q(String section, String group, int i) => Question.fromJson({
    'uid': '${group}_$i',
    'exam_uid': 'n3x',
    'section_id': section,
    'mondai_index': 1,
    'order_index': i,
    'question_type': 'mcq',
    'score_group': group,
    'points': 1,
    'explanation_vi': 'x',
    'linked_uids': <String>[],
    'prompt_jp': 'p',
    'options': ['a', 'b', 'c', 'd'],
    'correct_index': 0,
  })!;
  return ExamData(
    exam: examOf(
      uid: 'n3x',
      level: 'N3',
      passTotal: 95,
      groups: [
        {'id': 'language', 'title': 'Kiến thức ngôn ngữ', 'max': 60, 'cutoff': 19},
        {'id': 'reading', 'title': 'Đọc hiểu', 'max': 60, 'cutoff': 19},
        {'id': 'listening', 'title': 'Nghe hiểu', 'max': 60, 'cutoff': 19},
      ],
      sections: [
        {'id': 'vocab', 'title': 'Từ vựng', 'duration_minutes': 30, 'order_index': 1},
        {'id': 'grammar_reading', 'title': 'Ngữ pháp · Đọc hiểu', 'duration_minutes': 70, 'order_index': 2},
        {'id': 'listening', 'title': 'Nghe hiểu', 'duration_minutes': 40, 'order_index': 3, 'strict_single_play': true},
      ],
    ),
    packId: 'p',
    mediaDir: 'p',
    questions: [
      for (var i = 1; i <= 60; i++) q('vocab', 'language', i),
      for (var i = 1; i <= 60; i++) q('grammar_reading', 'reading', i),
      for (var i = 1; i <= 60; i++) q('listening', 'listening', i),
    ],
    passages: const [],
  );
}

void main() {
  late ProgressDatabase db;
  late FixedClock clock;
  late ExamSessionRepository repo;

  setUp(() {
    db = ProgressDatabase(NativeDatabase.memory());
    clock = FixedClock(DateTime.utc(2026, 11, 26, 9));
    repo = ExamSessionRepository(progress: db, clock: clock);
  });
  tearDown(() => db.close());

  test(
    'N3: tổng 110/180 nhưng Nghe 15 -> TRƯỢT + "Liệt phần Nghe hiểu" qua ExamEngine -> scoring -> exam_attempts',
    () async {
      final data = n3Exam();
      final e = ExamEngine(data: data, mode: ExamMode.strict, clock: clock);
      final sessionId = await repo.create('n3x', ExamMode.strict, e.draft);

      // language đúng 60/60, reading đúng 35/60, listening đúng 15/60 (còn lại trả lời sai) -> 60 + 35 + 15 = 110.
      void answerSection(String section, int correctCount) {
        final qs = data.questionsOf(section);
        for (var i = 0; i < qs.length; i++) {
          expect(e.answerChoice(qs[i].uid, i < correctCount ? 0 : 1), isTrue);
        }
      }

      answerSection('vocab', 60);
      expect(e.finishSection(), isTrue);
      answerSection('grammar_reading', 35);
      clock.value = clock.value.add(const Duration(minutes: 50));
      await repo.saveDraft(sessionId, e.draft);
      expect(e.finishSection(), isTrue);
      answerSection('listening', 15);
      clock.value = clock.value.add(const Duration(minutes: 10));
      expect(e.finishSection(), isTrue);
      expect(e.isFinished, isTrue);

      final sub = e.buildSubmission();
      expect(sub.result.total, 110);
      expect(sub.result.passed, isFalse);
      expect(sub.result.groups.map((g) => g.score), [60, 35, 15]);
      expect(sub.result.failedGroups.map((g) => g.id), ['listening']);
      expect(sub.result.failureReasons.first, startsWith('Liệt phần Nghe hiểu'));
      expect(sub.result.failureReasons.where((r) => r.startsWith('Tổng điểm')), isEmpty); // 110 >= 95

      final attemptId = await repo.submit(sessionId, 'n3x', sub);
      final row = (await repo.attempt(attemptId))!;
      expect(row.totalScore, 110);
      expect(row.isPassed, isFalse);
      expect(row.failedGroupsJson, '["listening"]');
      expect(row.groupScoresJson, '{"language":60,"reading":35,"listening":15}');
      expect(row.mode, 'strict');
      expect(row.durationSec, 60 * 60);
      expect(ExamSessionRepository.answersOf(row).length, 180);
      expect((await repo.session(sessionId))!.status, ExamSessionStatus.submitted);
    },
  );

  test('đề N3 đạt đủ: cả 3 nhóm >= điểm liệt và tổng >= 95 -> ĐỖ', () {
    final data = n3Exam();
    final answers = {for (final q in data.questions) q.uid: 0};
    final r = scoreCheck(data, answers);
    expect(r.passed, isTrue);
    expect(r.total, 180);
  });

  test('N3: tổng 100 nhưng một nhóm 18 (< 19) vẫn trượt vì điểm liệt', () {
    final data = n3Exam();
    final answers = <String, Object?>{
      for (final q in data.questions)
        q.uid: ((q.sectionId == 'listening' && int.parse(q.uid.split('_').last) <= 18) || q.sectionId != 'listening')
            ? 0
            : 1,
    };
    final r = scoreCheck(data, answers);
    expect(r.groups.last.score, 18);
    expect(r.total, 60 + 60 + 18);
    expect(r.passed, isFalse);
    expect(r.failureReasons.single, startsWith('Liệt phần Nghe hiểu'));
  });
}

ExamResult scoreCheck(ExamData data, Map<String, Object?> answers) {
  final e = ExamEngine(data: data, mode: ExamMode.practice, clock: FixedClock(DateTime.utc(2026)));
  for (final q in data.questions) {
    final v = answers[q.uid];
    if (v is int) e.answerChoice(q.uid, v);
  }
  e.finishExam();
  expect(ExamAnswers.isAnswered(data.questions.first, e.answerOf(data.questions.first.uid)), isTrue);
  return e.buildSubmission().result;
}
