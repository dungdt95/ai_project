import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/domain/logic/quiz_generator.dart';
import 'package:kids_video_english/domain/models/quiz_models.dart';

import 'test_topics.dart';

void _checkRound(QuizRound r) {
  if (r.type == GameType.memoryMatch) {
    expect(r.pairs, hasLength(3));
    expect(r.pairs.map((w) => w.id).toSet(), hasLength(3));
    expect(r.target, isNull);
  } else {
    expect(r.choices, hasLength(3));
    expect(r.choices.map((w) => w.id).toSet(), hasLength(3));
    expect(r.choices.where((w) => w.id == r.target!.id), hasLength(1));
  }
}

void main() {
  for (final n in [4, 30]) {
    group('$n từ', () {
      final words = makeWords(n);

      test('mixed qua 300 seed: hợp lệ, 3 kiểu, memory ≤ 2, không liền kề', () {
        for (var seed = 0; seed < 300; seed++) {
          final rounds = QuizGenerator(random: Random(seed)).generate(words);
          expect(rounds, hasLength(6));
          rounds.forEach(_checkRound);
          expect(rounds.map((r) => r.type).toSet(), hasLength(3));
          expect(
            rounds.where((r) => r.type == GameType.memoryMatch).length,
            lessThanOrEqualTo(2),
          );
          for (var i = 1; i < rounds.length; i++) {
            expect(rounds[i].type, isNot(rounds[i - 1].type), reason: '$seed');
          }
        }
      });

      for (final type in GameType.values) {
        test('single ${type.name}: 6 vòng, distractor khác target', () {
          for (var seed = 0; seed < 100; seed++) {
            final rounds = QuizGenerator(random: Random(seed))
                .generate(words, mode: QuizMode.single(type));
            expect(rounds, hasLength(6));
            for (final r in rounds) {
              expect(r.type, type);
              _checkRound(r);
              if (type != GameType.memoryMatch) {
                final others = r.choices.where((w) => w.id != r.target!.id);
                expect(others, hasLength(2));
                expect(others.every((w) => w.id != r.target!.id), isTrue);
              }
            }
          }
        });
      }

      test('target trong lựa chọn luôn thuộc danh sách từ', () {
        final ids = words.map((w) => w.id).toSet();
        final rounds = QuizGenerator(random: Random(9)).generate(words);
        for (final r in rounds) {
          for (final w in [...r.choices, ...r.pairs]) {
            expect(ids, contains(w.id));
          }
        }
      });
    });
  }

  test('30 từ: target không lặp trong phiên 6 vòng, mọi seed', () {
    final words = makeWords(30);
    for (var seed = 0; seed < 100; seed++) {
      final rounds = QuizGenerator(random: Random(seed))
          .generate(words, mode: const QuizMode.single(GameType.tapFind));
      expect(rounds.map((r) => r.target!.id).toSet(), hasLength(6));
    }
  });

  test('4 từ: phiên 6 vòng, target lặp nhưng không liền kề', () {
    for (var seed = 0; seed < 100; seed++) {
      final rounds = QuizGenerator(random: Random(seed)).generate(
        makeWords(4),
        mode: const QuizMode.single(GameType.balloonPop),
      );
      final first4 = rounds.take(4).map((r) => r.target!.id).toSet();
      expect(first4, hasLength(4), reason: 'đủ 4 từ trước khi lặp, seed $seed');
      for (var i = 1; i < rounds.length; i++) {
        expect(rounds[i].target!.id, isNot(rounds[i - 1].target!.id));
      }
    }
  });

  test('đúng 3 từ (biên tối thiểu) + memoryMatch dùng cả 3 từ', () {
    final rounds = QuizGenerator(
      random: Random(1),
    ).generate(makeWords(3), mode: const QuizMode.single(GameType.memoryMatch));
    for (final r in rounds) {
      expect(r.pairs.map((w) => w.id).toSet(), {'w0', 'w1', 'w2'});
    }
  });

  test('rounds âm → rỗng; 2 và 7 vòng vẫn hợp lệ', () {
    final g = QuizGenerator(random: Random(4));
    expect(g.generate(makeWords(5), rounds: -1), isEmpty);
    for (final n in [2, 3, 7, 12]) {
      final r = g.generate(makeWords(5), rounds: n);
      expect(r, hasLength(n));
      r.forEach(_checkRound);
    }
  });

  test('không đổi danh sách words đầu vào', () {
    final words = makeWords(6);
    final ids = words.map((w) => w.id).toList();
    QuizGenerator(random: Random(1)).generate(words);
    expect(words.map((w) => w.id).toList(), ids);
  });

  group('chấm sao theo đặc tả 9.3', () {
    test('6 vòng: 6,5→3; 4,3→2; 2,1,0→1', () {
      const expected = {6: 3, 5: 3, 4: 2, 3: 2, 2: 1, 1: 1, 0: 1};
      expected.forEach((f, s) {
        expect(QuizGenerator.scoreStars(f, 6), s, reason: '$f/6');
      });
    });

    test('summarize qua RoundOutcome', () {
      List<RoundOutcome> o(int ok, int total) => [
        for (var i = 0; i < total; i++) RoundOutcome(firstTry: i < ok),
      ];
      expect(QuizGenerator.summarize(o(5, 6)).stars, 3);
      expect(QuizGenerator.summarize(o(3, 6)).stars, 2);
      expect(QuizGenerator.summarize(o(2, 6)).stars, 1);
      expect(QuizGenerator.summarize(o(5, 6)).firstTryCount, 5);
      expect(QuizGenerator.summarize(const []).stars, 1);
    });

    test('memoryFirstTry: 0,1,2 sai → true; 3+ → false', () {
      expect([0, 1, 2, 3, 4].map(QuizGenerator.memoryFirstTry), [
        true,
        true,
        true,
        false,
        false,
      ]);
    });

    test(
      'tỉ lệ với số vòng khác: 4/5=80% → 3 sao, 3/5 → 2 sao, 2/5 → 1 sao',
      () {
        expect(QuizGenerator.scoreStars(4, 5), 3);
        expect(QuizGenerator.scoreStars(3, 5), 2);
        expect(QuizGenerator.scoreStars(2, 5), 1);
        expect(QuizGenerator.scoreStars(1, 2), 2);
      },
    );
  });
}
