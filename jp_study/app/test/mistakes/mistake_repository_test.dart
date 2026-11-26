import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/mistakes/mistake_question_resolver.dart';
import 'package:jpstudy/data/mistakes/mistake_repository.dart';
import 'package:jpstudy/data/quiz/quiz_generator.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';

import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  late ContentRepository content;
  late MistakeRepository repo;

  setUp(() async {
    env = TestEnv.create();
    content = ContentRepository(env.content);
    repo = MistakeRepository(
      progress: env.progress,
      clock: env.clock,
      content: content,
      srs: SrsRepository(progress: env.progress, clock: env.clock),
    );
    await env.importer.install(await env.buildSample());
  });
  tearDown(() async => env.dispose());

  test('recordWrong: lần đầu wrong_count=1; sai tiếp tăng, cập nhật last_wrong_at, mở lại is_resolved', () async {
    await repo.recordWrong(questionUid: 'n5s_q_p07', source: MistakeSource.drill, itemUids: ['n5s_g_0007']);
    var row = (await repo.get('n5s_q_p07'))!;
    expect((row.wrongCount, row.isResolved, row.source), (1, false, 'drill'));
    expect(MistakeRepository.itemUidsOf(row), ['n5s_g_0007']);
    expect(row.lastWrongAt, env.clock.nowMs());

    await repo.markResolved('n5s_q_p07');
    expect((await repo.get('n5s_q_p07'))!.isResolved, isTrue);
    expect(await repo.unresolved(), isEmpty);

    env.clock.value = env.clock.value.add(const Duration(hours: 1));
    await repo.recordWrong(questionUid: 'n5s_q_p07', source: MistakeSource.drill);
    row = (await repo.get('n5s_q_p07'))!;
    expect((row.wrongCount, row.isResolved), (2, false));
    expect(row.lastWrongAt, env.clock.nowMs());
    expect(MistakeRepository.itemUidsOf(row), ['n5s_g_0007'], reason: 'giữ danh sách mục cũ khi không truyền mới');
    expect(await repo.unresolved(), hasLength(1));
  });

  test('recordAnswer: đúng thì không ghi; sai thì ghi (API dùng chung cho exam M4)', () async {
    await repo.recordAnswer(questionUid: 'q1', source: MistakeSource.exam, correct: true);
    expect(await repo.get('q1'), isNull);
    await repo.recordAnswer(questionUid: 'q1', source: MistakeSource.exam, correct: false, itemUids: ['n5s_v_0001']);
    expect((await repo.get('q1'))!.source, 'exam');
  });

  test('Đưa vào ôn tập: tạo thẻ cho item_uids, không trùng, bỏ qua mục không còn', () async {
    await repo.recordWrong(
      questionUid: 'q1',
      source: MistakeSource.exam,
      itemUids: ['n5s_v_0001', 'n5s_g_0001', 'khong_con'],
    );
    final row = (await repo.get('q1'))!;
    expect(await repo.addToReview(row), 2);
    expect(await repo.addToReview(row), 0, reason: 'lần 2 không thêm trùng');
    expect(await env.progress.countSrsCards(), 2);
    final card = (await env.progress.getSrsCard('n5s_g_0001'))!;
    expect((card.itemType, card.state), ('grammar', 0));
  });

  test('watchUnresolvedCount phản ánh đúng', () async {
    final counts = <int>[];
    final sub = repo.watchUnresolvedCount().listen(counts.add);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await repo.recordWrong(questionUid: 'a', source: MistakeSource.quiz);
    await repo.recordWrong(questionUid: 'b', source: MistakeSource.quiz);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await repo.markResolved('a');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await sub.cancel();
    expect(counts.first, 0);
    expect(counts.last, 1);
  });

  group('MistakeQuestionResolver', () {
    late MistakeQuestionResolver resolver;
    setUp(() => resolver = MistakeQuestionResolver(content, random: Random(1)));

    test('câu của gói: dựng lại từ content.db', () async {
      await repo.recordWrong(questionUid: 'n5s_q_p07', source: MistakeSource.drill);
      final q = await resolver.resolve((await repo.get('n5s_q_p07'))!);
      expect(q, isA<StarOrderQuestion>());
      expect(q!.uid, 'n5s_q_p07');
    });

    test('câu quiz: sinh lại từ mục gốc, đáp án đúng giữ nguyên', () async {
      final uid = quizQuestionUid(QuizKind.wordToMeaning, 'n5s_v_0001');
      await repo.recordWrong(questionUid: uid, source: MistakeSource.quiz, itemUids: ['n5s_v_0001']);
      final q = (await resolver.resolve((await repo.get(uid))!))! as McqQuestion;
      expect(q.uid, uid);
      expect(q.options[q.correctIndex], 'tôi');
      expect(q.options.toSet(), hasLength(4));
    });

    test('gói bị tắt hoặc bị xoá -> null ("Nội dung không còn")', () async {
      final quizUid = quizQuestionUid(QuizKind.wordToMeaning, 'n5s_v_0001');
      await repo.recordWrong(questionUid: quizUid, source: MistakeSource.quiz);
      await repo.recordWrong(questionUid: 'n5s_q_p07', source: MistakeSource.drill);
      await env.content.setPackEnabled('n5_sample', false);
      expect(await resolver.resolve((await repo.get(quizUid))!), isNull);
      expect(await resolver.resolve((await repo.get('n5s_q_p07'))!), isNull);
      expect(await repo.unresolved(), hasLength(2), reason: 'dòng sổ vẫn còn để người dùng tự xoá');
      await repo.delete(quizUid);
      expect(await repo.get(quizUid), isNull);
    });

    test('uid không tồn tại -> null', () async {
      await repo.recordWrong(questionUid: 'khong_co', source: MistakeSource.exam);
      expect(await resolver.resolve((await repo.get('khong_co'))!), isNull);
    });
  });

  test('đồng hồ giả được dùng cho last_wrong_at', () async {
    env.clock.value = DateTime.utc(2030, 1, 1);
    await repo.recordWrong(questionUid: 'z', source: MistakeSource.quiz);
    expect((await repo.get('z'))!.lastWrongAt, DateTime.utc(2030, 1, 1).millisecondsSinceEpoch);
    expect(env.clock.nowMs(), DateTime.utc(2030, 1, 1).millisecondsSinceEpoch);
  });
}
