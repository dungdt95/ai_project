import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/data/chat/offline_drill_bot.dart';
import 'package:jpstudy/data/chat/offline_drill_loader.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/grammar/grammar_drill_ref.dart';
import 'package:jpstudy/data/mistakes/mistake_question_resolver.dart';
import 'package:jpstudy/data/mistakes/mistake_repository.dart';
import 'package:jpstudy/data/quiz/quiz_generator.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';

import '../support/pack_fixtures.dart';

McqQuestion mcq(String uid, {String prompt = 'Câu?'}) => Question.fromJson({
  'uid': uid,
  'exam_uid': null,
  'section_id': null,
  'mondai_index': 1,
  'order_index': 1,
  'question_type': 'mcq',
  'points': 1,
  'explanation_vi': 'Giải thích $uid',
  'linked_uids': const <String>[],
  'prompt_jp': prompt,
  'options': ['a', 'b', 'c', 'd'],
  'correct_index': 0,
}) as McqQuestion;

BotQuestion bq(String uid, BotSource s) => BotQuestion(uid: uid, source: s, question: mcq(uid));

void main() {
  group('selectBotQuestions', () {
    test('thứ tự: lỗi sai → drill liên quan → thẻ hay quên; giữ thứ tự đầu vào', () {
      final out = selectBotQuestions(
        mistakes: [bq('m1', BotSource.mistake), bq('m2', BotSource.mistake)],
        drills: [bq('d1', BotSource.grammarDrill)],
        weak: [bq('w1', BotSource.weakCard)],
      );
      expect([for (final q in out) q.uid], ['m1', 'm2', 'd1', 'w1']);
    });

    test('giới hạn từng nhóm và tổng; bỏ trùng uid', () {
      final out = selectBotQuestions(
        mistakes: [for (var i = 0; i < 10; i++) bq('m$i', BotSource.mistake), bq('m0', BotSource.mistake)],
        drills: [for (var i = 0; i < 10; i++) bq('d$i', BotSource.grammarDrill)],
        weak: [for (var i = 0; i < 10; i++) bq('w$i', BotSource.weakCard)],
      );
      expect(out.where((q) => q.source == BotSource.mistake), hasLength(maxBotMistakes));
      expect(out.where((q) => q.source == BotSource.grammarDrill), hasLength(maxBotDrills));
      expect(
        out.where((q) => q.source == BotSource.weakCard),
        hasLength(maxBotQuestions - maxBotMistakes - maxBotDrills),
      );
      expect(out, hasLength(maxBotQuestions), reason: 'tổng bị chặn ở 12, nhóm cuối bị cắt bớt');
      expect(out.length, lessThanOrEqualTo(maxBotQuestions));
      expect({for (final q in out) q.uid}.length, out.length);
    });

    test('tất định: cùng đầu vào → cùng đầu ra; rỗng → rỗng', () {
      List<String> run() => [
        for (final q in selectBotQuestions(mistakes: [bq('a', BotSource.mistake)], weak: [bq('b', BotSource.weakCard)]))
          q.uid,
      ];
      expect(run(), run());
      expect(selectBotQuestions(), isEmpty);
    });
  });

  group('OfflineDrillBot (máy trạng thái)', () {
    OfflineDrillBot bot3() => OfflineDrillBot([for (var i = 1; i <= 3; i++) bq('q$i', BotSource.mistake)]);

    test('hỏi → đáp → câu tiếp → ... → hết; đếm đúng', () {
      final b = bot3();
      expect((b.index, b.total, b.finished, b.current!.uid), (0, 3, false, 'q1'));
      var r = b.answer(correct: true);
      expect(r.correct, isTrue);
      expect(r.text, isNotEmpty);
      expect(b.current, isNull, reason: 'đã đáp, chờ Câu tiếp');
      expect(b.answered!.uid, 'q1');
      expect(b.answeredCorrectly, isTrue);
      expect(b.next(), isTrue);
      expect(b.current!.uid, 'q2');

      r = b.answer(correct: false);
      expect(r.correct, isFalse);
      expect(r.text, contains('Chưa đúng'));
      expect(b.answeredCorrectly, isFalse);
      expect(b.next(), isTrue);
      b.answer(correct: true);
      expect(b.finished, isFalse, reason: 'câu cuối chưa chốt đến khi bấm tiếp');
      expect(b.next(), isFalse);
      expect(b.finished, isTrue);
      expect(b.correctCount, 2);
      expect(b.current, isNull);
      expect(b.answered, isNull);
      expect(b.summary(), contains('2/3'));
    });

    test('gọi sai thời điểm → StateError; next khi chưa đáp trả false', () {
      final b = bot3();
      expect(b.next(), isFalse);
      b.answer(correct: true);
      expect(() => b.answer(correct: true), throwsStateError);
      final empty = OfflineDrillBot(const []);
      expect(empty.finished, isTrue);
      expect(() => empty.answer(correct: true), throwsStateError);
      expect(empty.summary(), contains('Chưa có câu nào'));
    });

    test('lời khen tất định theo số thứ tự câu, không ngẫu nhiên', () {
      String praise(int upTo) {
        final b = OfflineDrillBot([for (var i = 0; i <= upTo; i++) bq('q$i', BotSource.mistake)]);
        for (var i = 0; i < upTo; i++) {
          b.answer(correct: true);
          b.next();
        }
        return b.answer(correct: true).text;
      }

      expect(praise(2), praise(2));
      expect(praise(0), isNot(praise(1)));
    });

    test('tổng kết theo mức điểm', () {
      OfflineDrillBot run(List<bool> rs) {
        final b = OfflineDrillBot([for (var i = 0; i < rs.length; i++) bq('q$i', BotSource.mistake)]);
        for (final r in rs) {
          b.answer(correct: r);
          b.next();
        }
        return b;
      }

      expect(run([true, true]).summary(), contains('Hoàn hảo'));
      expect(run([true, false]).summary(), contains('Khá tốt'));
      expect(run([false, false, true]).summary(), contains('Đừng nản'));
    });
  });

  group('OfflineDrillLoader (dữ liệu thật của gói mẫu)', () {
    late TestEnv env;
    late ContentRepository content;
    late MistakeRepository mistakes;
    late OfflineDrillLoader loader;

    setUp(() async {
      env = TestEnv.create();
      content = ContentRepository(env.content);
      mistakes = MistakeRepository(
        progress: env.progress,
        clock: env.clock,
        content: content,
        srs: SrsRepository(progress: env.progress, clock: env.clock),
      );
      loader = OfflineDrillLoader(
        content: content,
        progress: env.progress,
        mistakes: mistakes,
        resolver: MistakeQuestionResolver(content, random: Random(1)),
        random: Random(7),
      );
      await env.importer.install(await env.buildSample());
    });
    tearDown(() => env.dispose());

    Future<void> weak(String uid, int lapses, {String type = 'vocab'}) => env.progress.customStatement(
      "INSERT INTO srs_cards (item_uid, item_type, lapses, due_at, created_at) VALUES ('$uid','$type',$lapses,1,1)",
    );

    test('không có dữ liệu → bộ rỗng', () async {
      expect(await loader.load(), isEmpty);
    });

    test('lỗi sai (mới nhất trước) + drill của mẫu ngữ pháp liên quan + thẻ lapses ≥ 2', () async {
      final quizUid = quizQuestionUid(QuizKind.wordToMeaning, 'n5s_v_0001');
      await mistakes.recordWrong(questionUid: 'n5s_q_p07', source: MistakeSource.drill, itemUids: ['n5s_g_0007']);
      env.clock.value = env.clock.value.add(const Duration(minutes: 5));
      await mistakes.recordWrong(questionUid: quizUid, source: MistakeSource.quiz, itemUids: ['n5s_v_0001']);
      await weak('n5s_v_0002', 3);
      await weak('n5s_v_0003', 1); // chưa đủ 2 → bị loại
      await weak('n5s_v_0004', 2);

      final out = await loader.load();
      final bySource = {
        for (final s in BotSource.values) s: [for (final q in out.where((q) => q.source == s)) q.uid],
      };
      expect(bySource[BotSource.mistake], [quizUid, 'n5s_q_p07'], reason: 'mới sai nhất trước');
      expect(bySource[BotSource.grammarDrill], isNotEmpty);
      expect(bySource[BotSource.grammarDrill]!.length, lessThanOrEqualTo(2), reason: 'tối đa 2 drill mỗi mẫu');
      for (final u in bySource[BotSource.grammarDrill]!) {
        expect(u, startsWith('drill:n5s_g_0007:'));
      }
      expect(bySource[BotSource.weakCard], [
        quizQuestionUid(QuizKind.wordToMeaning, 'n5s_v_0002'),
        quizQuestionUid(QuizKind.wordToMeaning, 'n5s_v_0004'),
      ], reason: 'lapses cao trước, lapses 1 bị loại');
      // Câu của thẻ hay quên là trắc nghiệm 4 lựa chọn "Nghĩa của 「X」 là gì?".
      final w = out.firstWhere((q) => q.source == BotSource.weakCard).question! as McqQuestion;
      expect(w.options, hasLength(4));
      expect(w.promptJp, startsWith('Nghĩa của'));
      // Thứ tự nhóm: lỗi sai → drill → thẻ hay quên.
      final order = [for (final q in out) q.source.index];
      expect(order, [...order]..sort());
    });

    test('tất định: cùng dữ liệu + cùng seed → cùng bộ câu và cùng thứ tự đáp án', () async {
      await weak('n5s_v_0002', 4);
      OfflineDrillLoader make() => OfflineDrillLoader(
        content: content,
        progress: env.progress,
        mistakes: mistakes,
        resolver: MistakeQuestionResolver(content, random: Random(1)),
        random: Random(99),
      );
      List<String> opts(List<BotQuestion> l) => [for (final q in l) ...(q.question! as McqQuestion).options];
      expect(opts(await make().load()), opts(await make().load()));
    });

    test('câu đã giải quyết không vào bộ; gói tắt → câu của gói không còn', () async {
      await mistakes.recordWrong(questionUid: 'n5s_q_p07', source: MistakeSource.drill, itemUids: ['n5s_g_0007']);
      await mistakes.markResolved('n5s_q_p07');
      expect(await loader.load(), isEmpty);
      await mistakes.recordWrong(questionUid: 'n5s_q_p07', source: MistakeSource.drill, itemUids: ['n5s_g_0007']);
      await env.content.setPackEnabled('n5_sample', false);
      expect(await loader.load(), isEmpty);
    });

    test('mini-drill sai trong Sổ lỗi sai được dựng lại thành câu drill của bot', () async {
      final ref = GrammarDrillRef.allOf('n5s_g_0007', (await content.grammar('n5s_g_0007'))!.extras).first;
      await mistakes.recordWrong(questionUid: ref.uid, source: MistakeSource.drill, itemUids: ['n5s_g_0007']);
      final out = await loader.load();
      final q = out.firstWhere((q) => q.uid == ref.uid);
      expect((q.source, q.drill?.uid), (BotSource.mistake, ref.uid));
      expect(q.question, isNull);
      expect(q.promptText, isNotEmpty);
      expect(q.explanation, isNotEmpty);
      // Drill đã có trong lỗi sai thì không bị lặp ở nhóm drill liên quan.
      expect(out.where((x) => x.uid == ref.uid), hasLength(1));
    });
  });
}
