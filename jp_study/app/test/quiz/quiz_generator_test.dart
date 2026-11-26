import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/quiz/quiz_generator.dart';
import 'package:jpstudy/data/quiz/quiz_item.dart';

import '../support/pack_fixtures.dart';

QuizItem item(int n, {String type = 'vocab', String? reading, String? meaning, Set<String>? readings}) => QuizItem(
  uid: 'u$n',
  type: type,
  packId: 'p',
  word: 'w$n',
  meaning: meaning ?? 'm$n',
  reading: reading ?? 'r$n',
  readings: readings ?? {reading ?? 'r$n'},
);

void main() {
  final pool = [for (var i = 1; i <= 12; i++) item(i)];

  group('QuizGenerator (Random có seed)', () {
    for (final kind in QuizKind.values) {
      test('${kind.id}: 4 lựa chọn, đáp án nhiễu khác đáp án đúng và khác nhau, uid đúng dạng', () {
        for (var seed = 0; seed < 20; seed++) {
          final b = QuizGenerator(Random(seed)).build(pool, kind, 10);
          expect(b.questions, hasLength(10));
          final uids = <String>{};
          for (final q in b.questions) {
            expect(q.options, hasLength(4));
            expect(q.options.toSet(), hasLength(4), reason: 'không trùng nhau/trùng đáp án đúng');
            expect(q.correctIndex, inInclusiveRange(0, 3));
            final parsed = parseQuizQuestionUid(q.uid)!;
            expect(q.uid, 'quiz:${kind.id}:${parsed.itemUid}');
            expect(q.linkedUids, [parsed.itemUid]);
            uids.add(q.uid);
            final it = pool.firstWhere((e) => e.uid == parsed.itemUid);
            final expected = switch (kind) {
              QuizKind.meaningToWord => it.word,
              QuizKind.wordToMeaning => it.meaning,
              QuizKind.wordToReading => it.reading,
            };
            expect(q.options[q.correctIndex], expected);
          }
          expect(uids, hasLength(10), reason: 'mỗi mục tối đa 1 câu');
        }
      });
    }

    test('cùng seed -> cùng bộ câu; khác seed -> khác', () {
      final a = QuizGenerator(Random(5)).build(pool, QuizKind.wordToMeaning, 5);
      final b = QuizGenerator(Random(5)).build(pool, QuizKind.wordToMeaning, 5);
      expect([for (final q in a.questions) q.payloadJson()], [for (final q in b.questions) q.payloadJson()]);
      final c = QuizGenerator(Random(6)).build(pool, QuizKind.wordToMeaning, 5);
      expect([for (final q in c.questions) q.uid], isNot([for (final q in a.questions) q.uid]));
    });

    test('đáp án nhiễu cùng loại: Kanji không lẫn từ vựng', () {
      final mixed = [for (var i = 1; i <= 6; i++) item(i), for (var i = 7; i <= 12; i++) item(i, type: 'kanji')];
      for (var seed = 0; seed < 20; seed++) {
        final b = QuizGenerator(Random(seed)).build(mixed, QuizKind.wordToMeaning, 12);
        for (final q in b.questions) {
          final src = mixed.firstWhere((e) => e.uid == parseQuizQuestionUid(q.uid)!.itemUid);
          for (final o in q.options) {
            final owner = mixed.firstWhere((e) => e.meaning == o);
            expect(owner.type, src.type);
          }
        }
      }
    });

    test('đáp án nhiễu không trùng chữ dù hai mục có cùng nghĩa', () {
      final dup = [item(1, meaning: 'giống'), item(2, meaning: 'giống'), item(3), item(4), item(5)];
      final b = QuizGenerator(Random(1)).build(dup, QuizKind.wordToMeaning, 5);
      for (final q in b.questions) {
        expect(q.options.toSet(), hasLength(4));
      }
      // Mục 1 và 2 cùng nghĩa 'giống' nên mỗi mục chỉ còn 3 nghĩa khác (3, 4, 5) -> vẫn đủ.
      expect(b.questions, hasLength(5));
    });

    test('Kanji nhiều âm đọc: đáp án nhiễu không trùng bất kỳ âm đọc hợp lệ nào', () {
      final ks = [
        item(1, type: 'kanji', reading: 'ひ', readings: {'ひ', 'ニチ'}),
        item(2, type: 'kanji', reading: 'ニチ', readings: {'ニチ'}),
        item(3, type: 'kanji', reading: 'つき', readings: {'つき'}),
        item(4, type: 'kanji', reading: 'やま', readings: {'やま'}),
        item(5, type: 'kanji', reading: 'かわ', readings: {'かわ'}),
      ];
      for (var seed = 0; seed < 30; seed++) {
        final b = QuizGenerator(Random(seed)).build(ks, QuizKind.wordToReading, 5);
        final q1 = b.questions.firstWhere((q) => q.uid.endsWith(':u1'));
        expect(q1.options, isNot(contains('ニチ')), reason: 'ニチ cũng là âm đọc đúng của 日');
        expect(q1.options[q1.correctIndex], 'ひ');
      }
    });

    test('từ kana (reading = null) không có câu đọc', () {
      final kana = [
        for (var i = 1; i <= 8; i++) QuizItem(uid: 'k$i', type: 'vocab', packId: 'p', word: 'かな$i', meaning: 'm$i'),
      ];
      expect(() => QuizGenerator(Random(1)).build(kana, QuizKind.wordToReading, 5), throwsA(isA<QuizNotEnoughItems>()));
      expect(QuizGenerator(Random(1)).build(kana, QuizKind.wordToMeaning, 5).questions, hasLength(5));
    });

    test('ít hơn 4 mục khác nhau -> QuizNotEnoughItems với thông báo tiếng Việt', () {
      final three = [item(1), item(2), item(3)];
      expect(
        () => QuizGenerator(Random(1)).build(three, QuizKind.meaningToWord, 5),
        throwsA(isA<QuizNotEnoughItems>().having((e) => e.message, 'message', contains('4 mục'))),
      );
      expect(() => QuizGenerator().build(const [], QuizKind.meaningToWord, 5), throwsA(isA<QuizNotEnoughItems>()));
      // 4 mục nhưng chỉ 3 nghĩa khác nhau -> mục nào cũng thiếu 1 đáp án nhiễu.
      final sameMeaning = [item(1, meaning: 'a'), item(2, meaning: 'a'), item(3), item(4)];
      expect(
        () => QuizGenerator(Random(1)).build(sameMeaning, QuizKind.wordToMeaning, 5),
        throwsA(isA<QuizNotEnoughItems>()),
      );
    });

    test('yêu cầu nhiều hơn số mục có: trả đủ số có thể và ghi nhận requested', () {
      final b = QuizGenerator(Random(1)).build([for (var i = 1; i <= 6; i++) item(i)], QuizKind.meaningToWord, 20);
      expect(b.questions, hasLength(6));
      expect(b.requested, 20);
    });

    test('rebuild dựng lại câu cho một mục từ uid câu', () {
      final it = pool[3];
      final q = QuizGenerator(Random(9)).rebuild(it, pool, QuizKind.wordToMeaning)!;
      expect(q.uid, 'quiz:word_meaning:u4');
      expect(q.options[q.correctIndex], 'm4');
      expect(QuizGenerator().rebuild(it, [it], QuizKind.wordToMeaning), isNull);
    });

    test('parseQuizQuestionUid', () {
      expect(parseQuizQuestionUid('quiz:word_reading:n5s_v_0001')!.kind, QuizKind.wordToReading);
      expect(parseQuizQuestionUid('quiz:word_reading:n5s_v_0001')!.itemUid, 'n5s_v_0001');
      expect(parseQuizQuestionUid('n5s_q_p01'), isNull);
      expect(parseQuizQuestionUid('quiz:khong_biet:x'), isNull);
    });
  });

  group('Nguồn từ content.db (gói mẫu)', () {
    late TestEnv env;
    setUp(() async {
      env = TestEnv.create();
      await env.importer.install(await env.buildSample());
    });
    tearDown(() async => env.dispose());

    test('quizItems: 50 từ + 20 Kanji; kanji lấy kun rồi on; từ kana không có reading', () async {
      final items = await ContentRepository(env.content).quizItems(packId: 'n5_sample');
      expect(items.where((i) => i.type == 'vocab'), hasLength(50));
      expect(items.where((i) => i.type == 'kanji'), hasLength(20));
      final nichi = items.firstWhere((i) => i.uid == 'n5s_k_0001');
      expect(nichi.reading, 'ひ');
      expect(nichi.readings, containsAll(['ひ', 'ニチ', 'ジツ']));
      for (final kind in QuizKind.values) {
        final b = QuizGenerator(Random(3)).build(items, kind, 20);
        expect(b.questions, isNotEmpty);
        for (final q in b.questions) {
          expect(q.options.toSet(), hasLength(4));
        }
      }
    });

    test('gói đang tắt không làm nguồn quiz', () async {
      await env.content.setPackEnabled('n5_sample', false);
      expect(await ContentRepository(env.content).quizItems(), isEmpty);
    });
  });
}
