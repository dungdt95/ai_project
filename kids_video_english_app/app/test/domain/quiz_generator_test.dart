import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/domain/logic/quiz_generator.dart';
import 'package:kids_video_english/domain/models/quiz_models.dart';

import 'test_topics.dart';

void main() {
  group('scoreStars', () {
    test('ngưỡng 6 vòng', () {
      expect(QuizGenerator.scoreStars(6, 6), 3);
      expect(QuizGenerator.scoreStars(5, 6), 3);
      expect(QuizGenerator.scoreStars(4, 6), 2);
      expect(QuizGenerator.scoreStars(3, 6), 2);
      expect(QuizGenerator.scoreStars(2, 6), 1);
      expect(QuizGenerator.scoreStars(0, 6), 1);
    });

    test('biên: total = 0, firstTry vượt total', () {
      expect(QuizGenerator.scoreStars(0, 0), 1);
      expect(QuizGenerator.scoreStars(9, 6), 3);
      expect(QuizGenerator.scoreStars(-1, 6), 1);
    });

    test('theo tỉ lệ với số vòng khác', () {
      expect(QuizGenerator.scoreStars(4, 5), 3);
      expect(QuizGenerator.scoreStars(3, 5), 2);
      expect(QuizGenerator.scoreStars(2, 5), 1);
    });

    test('summarize', () {
      final r = QuizGenerator.summarize([
        for (var i = 0; i < 6; i++) RoundOutcome(firstTry: i < 5),
      ]);
      expect((r.stars, r.firstTryCount, r.total), (3, 5, 6));
    });

    test('memoryFirstTry', () {
      expect(QuizGenerator.memoryFirstTry(0), isTrue);
      expect(QuizGenerator.memoryFirstTry(2), isTrue);
      expect(QuizGenerator.memoryFirstTry(3), isFalse);
    });
  });

  group('generate', () {
    final words = makeWords(8);

    test('cùng seed → cùng kết quả', () {
      List<String> sig(int seed) => QuizGenerator(random: Random(seed))
          .generate(words)
          .map(
            (r) =>
                '${r.type.name}:${r.target?.id}:${r.choices.map((c) => c.id)}:${r.pairs.map((c) => c.id)}',
          )
          .toList();
      expect(sig(7), sig(7));
    });

    test('mixed: 6 vòng, 3 kiểu, không liền kề, memory ≤ 2, nhiều seed', () {
      for (var seed = 0; seed < 300; seed++) {
        final rounds = QuizGenerator(random: Random(seed)).generate(words);
        expect(rounds, hasLength(6));
        final types = rounds.map((r) => r.type).toList();
        expect(types.toSet(), hasLength(3), reason: 'seed $seed');
        for (var i = 1; i < types.length; i++) {
          expect(types[i], isNot(types[i - 1]), reason: 'seed $seed');
        }
        expect(
          types.where((t) => t == GameType.memoryMatch).length,
          lessThanOrEqualTo(2),
        );
      }
    });

    test('vòng chọn: 3 lựa chọn khác nhau, chứa target', () {
      for (var seed = 0; seed < 100; seed++) {
        for (final r in QuizGenerator(random: Random(seed)).generate(words)) {
          if (r.type == GameType.memoryMatch) {
            expect(r.pairs, hasLength(3));
            expect(r.pairs.map((w) => w.id).toSet(), hasLength(3));
            expect(r.target, isNull);
          } else {
            expect(r.choices, hasLength(3));
            expect(r.choices.map((w) => w.id).toSet(), hasLength(3));
            expect(r.choices.map((w) => w.id), contains(r.target!.id));
          }
        }
      }
    });

    test('target không lặp khi đủ từ', () {
      for (var seed = 0; seed < 100; seed++) {
        final targets = QuizGenerator(random: Random(seed))
            .generate(words, mode: const QuizMode.single(GameType.tapFind))
            .map((r) => r.target!.id)
            .toList();
        expect(targets.toSet(), hasLength(6));
      }
    });

    test('single: 6 vòng cùng kiểu', () {
      for (final t in [
        GameType.tapFind,
        GameType.balloonPop,
        GameType.feedMomo,
        GameType.memoryMatch,
      ]) {
        final rounds = QuizGenerator(random: Random(1))
            .generate(words, mode: QuizMode.single(t));
        expect(rounds, hasLength(6));
        expect(rounds.every((r) => r.type == t), isTrue);
      }
    });

    test('ít từ (3): vẫn tạo được; target lặp nhưng không liền kề', () {
      final rounds = QuizGenerator(
        random: Random(3),
      ).generate(makeWords(3), mode: const QuizMode.single(GameType.feedMomo));
      for (var i = 1; i < rounds.length; i++) {
        expect(rounds[i].target!.id, isNot(rounds[i - 1].target!.id));
      }
      for (final r in rounds) {
        expect(r.choices.map((w) => w.id).toSet(), hasLength(3));
      }
    });

    test('số vòng khác và biên', () {
      final g = QuizGenerator(random: Random(2));
      expect(g.generate(words, rounds: 0), isEmpty);
      final r10 = g.generate(words, rounds: 10);
      expect(r10, hasLength(10));
      expect(
        r10.where((r) => r.type == GameType.memoryMatch).length,
        lessThanOrEqualTo(2),
      );
      expect(g.generate(words, rounds: 1), hasLength(1));
    });

    test('< 3 từ → ArgumentError', () {
      expect(() => QuizGenerator().generate(makeWords(2)), throwsArgumentError);
    });
  });
}
