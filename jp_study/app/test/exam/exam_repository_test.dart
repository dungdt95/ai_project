import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/exam/exam_content_repository.dart';
import 'package:jpstudy/data/exam/exam_data.dart';
import 'package:jpstudy/data/exam/exam_engine.dart';
import 'package:jpstudy/data/exam/exam_review_service.dart';
import 'package:jpstudy/data/exam/exam_session_repository.dart';
import 'package:jpstudy/data/mistakes/mistake_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';

import '../support/pack_fixtures.dart';
import 'exam_test_support.dart';

void main() {
  group('ExamSessionRepository', () {
    late ProgressDatabase db;
    late FixedClock clock;
    late ExamSessionRepository repo;
    late ExamData data;

    ExamEngine engine() => ExamEngine(data: data, mode: ExamMode.practice, clock: clock);

    setUp(() {
      db = ProgressDatabase(NativeDatabase.memory());
      clock = FixedClock(DateTime.utc(2026, 11, 26, 9));
      repo = ExamSessionRepository(progress: db, clock: clock);
      data = sampleExamData();
    });
    tearDown(() => db.close());

    test('lưu nháp sau mỗi thao tác và đọc lại đúng (câu, Flag, đáp án, mốc phần)', () async {
      final e = engine();
      final id = await repo.create('ex1', ExamMode.practice, e.draft);
      e.answerChoice('q1', 2);
      e.toggleFlag('q2');
      e.next();
      await repo.saveDraft(id, e.draft);
      final row = (await repo.inProgress('ex1'))!;
      expect(row.id, id);
      expect(row.mode, 'practice');
      final back = ExamEngine(
        data: data,
        mode: ExamMode.practice,
        clock: clock,
        draft: ExamSessionRepository.draftOf(row),
      );
      expect(back.answerOf('q1'), 2);
      expect(back.isFlagged('q2'), isTrue);
      expect(back.currentQuestion!.uid, 'q2');
    });

    test('mỗi đề tối đa 1 phiên in_progress: tạo phiên mới thì phiên cũ thành abandoned', () async {
      final first = await repo.create('ex1', ExamMode.practice, engine().draft);
      final other = await repo.create('ex2', ExamMode.practice, engine().draft);
      final second = await repo.create('ex1', ExamMode.strict, engine().draft);
      expect((await repo.session(first))!.status, ExamSessionStatus.abandoned);
      expect((await repo.session(second))!.status, ExamSessionStatus.inProgress);
      expect((await repo.session(other))!.status, ExamSessionStatus.inProgress); // đề khác không bị ảnh hưởng
      expect((await repo.inProgress('ex1'))!.id, second);
    });

    test('abandon + saveDraft không ghi đè phiên đã bỏ/nộp', () async {
      final e = engine();
      final id = await repo.create('ex1', ExamMode.practice, e.draft);
      await repo.abandon(id);
      e.answerChoice('q1', 1);
      await repo.saveDraft(id, e.draft);
      expect((await repo.session(id))!.answersJson, '{}');
      expect(await repo.inProgress('ex1'), isNull);
    });

    test('submit: ghi exam_attempts và đặt phiên submitted; thống kê số lần + điểm cao nhất', () async {
      final e = engine();
      final id = await repo.create('ex1', ExamMode.practice, e.draft);
      e.answerChoice('q1', 0);
      e.finishExam();
      final attemptId = await repo.submit(id, 'ex1', e.buildSubmission());
      final a = (await repo.attempt(attemptId))!;
      expect((a.examUid, a.mode, a.isPassed), ('ex1', 'practice', false));
      expect(ExamSessionRepository.answersOf(a), {'q1': 0});
      expect((await repo.session(id))!.status, ExamSessionStatus.submitted);
      expect(await repo.inProgress('ex1'), isNull);

      final stats = (await repo.watchStats().first)['ex1']!;
      expect(stats.attempts, 1);
      expect(stats.bestScore, a.totalScore);
      expect((await repo.attempts('ex1')).single.id, attemptId);
    });
  });

  group('Với gói mẫu n5_sample', () {
    late TestEnv env;
    late ContentRepository content;
    late ExamContentRepository exams;
    late MistakeRepository mistakes;
    late SrsRepository srs;
    late ExamReviewService review;

    setUp(() async {
      env = TestEnv.create();
      content = ContentRepository(env.content);
      exams = ExamContentRepository(env.content, content);
      srs = SrsRepository(progress: env.progress, clock: env.clock);
      mistakes = MistakeRepository(progress: env.progress, clock: env.clock, content: content, srs: srs);
      review = ExamReviewService(mistakes: mistakes, content: content, srs: srs);
      await env.importer.install(await env.buildSample());
    });
    tearDown(() async => env.dispose());

    test('danh sách đề lọc theo cấp và chỉ gồm gói đang bật', () async {
      expect((await exams.exams()).map((e) => e.uid), ['n5s_exam_01']);
      expect((await exams.exams(level: 'N5')).single.questionCount, 26);
      expect(await exams.exams(level: 'N3'), isEmpty);
      await env.content.setPackEnabled('n5_sample', false);
      expect(await exams.exams(), isEmpty);
      expect(await exams.examData('n5s_exam_01'), isNull);
    });

    test('examData: 3 phần theo order_index, câu sắp theo phần, có đoạn văn và thư mục gói', () async {
      final d = (await exams.examData('n5s_exam_01'))!;
      expect(d.sections.map((s) => s.id), ['vocab', 'grammar_reading', 'listening']);
      expect(d.questionsOf('vocab').length, 8);
      expect(d.questionsOf('grammar_reading').length, 12);
      expect(d.questionsOf('listening').length, 6);
      expect(d.questions.map((q) => q.sectionId).toSet().length, 3);
      expect(d.questions.first.uid, 'n5s_q_001');
      expect(d.passages.keys, containsAll(['n5s_p_01', 'n5s_p_02']));
      expect(d.mediaDir, isNotEmpty);
      expect(d.sections.last.strictSinglePlay, isTrue);
    });

    test('câu sai (kể cả bỏ trống) vào mistake_bank source=exam; làm sai lại tăng wrong_count', () async {
      final d = (await exams.examData('n5s_exam_01'))!;
      final answers = <String, Object?>{
        for (final q in d.questions) q.uid: q is StarOrderQuestion ? q.correctOrder : q.correctAnswer,
      };
      answers['n5s_q_001'] = (d.question('n5s_q_001')!.correctAnswer + 1) % 4; // sai
      answers.remove('n5s_q_002'); // bỏ trống
      expect(await review.recordMistakes(d, answers), 2);
      final row = (await mistakes.get('n5s_q_001'))!;
      expect((row.source, row.wrongCount), (MistakeSource.exam, 1));
      expect(MistakeRepository.itemUidsOf(row), d.question('n5s_q_001')!.linkedUids);
      await review.recordMistakes(d, answers);
      expect((await mistakes.get('n5s_q_001'))!.wrongCount, 2);
      expect(await mistakes.get('n5s_q_003'), isNull);
    });

    test('đẩy kiến thức sai sang ôn tập: thêm thẻ không trùng và báo số thẻ', () async {
      final d = (await exams.examData('n5s_exam_01'))!;
      final answers = <String, Object?>{}; // bỏ trống toàn bộ = sai toàn bộ
      final wanted = {for (final q in d.questions) ...q.linkedUids};
      final known = await content.itemTypesOf(wanted);
      expect(known, isNotEmpty);
      final added = await review.pushWrongToReview(d, answers);
      expect(added, known.length);
      expect(await env.progress.select(env.progress.srsCards).get(), hasLength(known.length));
      expect(await review.pushWrongToReview(d, answers), 0); // gọi lại không trùng
    });
  });
}
