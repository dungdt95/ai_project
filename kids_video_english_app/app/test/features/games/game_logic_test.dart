import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';
import 'package:kids_video_english/features/game_quiz/logic/attempt_tracker.dart';
import 'package:kids_video_english/features/game_quiz/logic/memory_board.dart';

import 'game_test_helpers.dart';

void main() {
  group('AttemptTracker', () {
    test('đúng ngay lần đầu', () {
      final t = AttemptTracker()..recordCorrect();
      expect(t.firstTry, isTrue);
      expect(t.outcome.firstTry, isTrue);
      expect(t.showHint, isFalse);
    });

    test('sai 1 lần: không còn firstTry, chưa gợi ý', () {
      final t = AttemptTracker()..recordWrong();
      expect(t.firstTry, isFalse);
      expect(t.showHint, isFalse);
    });

    test('sai 2 lần: gợi ý; đúng rồi thì tắt gợi ý', () {
      final t = AttemptTracker()
        ..recordWrong()
        ..recordWrong();
      expect(t.showHint, isTrue);
      t.recordCorrect();
      expect(t.showHint, isFalse);
      expect(t.solved, isTrue);
    });

    test('sau khi đã đúng, chạm sai không làm tăng số lần sai', () {
      final t = AttemptTracker()..recordCorrect();
      t.recordWrong();
      expect(t.wrong, 0);
    });
  });

  group('MemoryBoard', () {
    final words = quizTopic().words.take(3).toList();

    test('có 6 thẻ, mỗi từ đúng 2 thẻ với id duy nhất', () {
      final b = MemoryBoard(words, Random(1));
      expect(b.cards, hasLength(6));
      expect(b.cards.map((c) => c.id).toSet(), hasLength(6));
      for (final w in words) {
        expect(b.cards.where((c) => c.word.id == w.id), hasLength(2));
      }
    });

    int indexOf(MemoryBoard b, TopicWord w, int copy) =>
        b.cards.indexWhere((c) => c.word.id == w.id && c.copy == copy);

    test('lật đúng cặp → match; xong 3 cặp → complete, wrong = 0', () {
      final b = MemoryBoard(words, Random(2));
      for (final w in words) {
        expect(b.flip(indexOf(b, w, 0)), FlipResult.first);
        expect(b.flip(indexOf(b, w, 1)), FlipResult.match);
      }
      expect(b.complete, isTrue);
      expect(b.wrong, 0);
    });

    test('lật sai → mismatch, đếm lỗi, chặn lật thêm đến khi úp lại', () {
      final b = MemoryBoard(words, Random(3));
      expect(b.flip(indexOf(b, words[0], 0)), FlipResult.first);
      expect(b.flip(indexOf(b, words[1], 0)), FlipResult.mismatch);
      expect(b.wrong, 1);
      expect(b.lastMismatchWordId, words[0].id);
      expect(b.flip(indexOf(b, words[2], 0)), FlipResult.ignored);
      b.hideMismatch();
      expect(b.flip(indexOf(b, words[2], 0)), FlipResult.first);
    });

    test('lật lại thẻ đang mở, thẻ đã ghép hoặc chỉ số lạ bị bỏ qua', () {
      final b = MemoryBoard(words, Random(4));
      final i = indexOf(b, words[0], 0);
      b.flip(i);
      expect(b.flip(i), FlipResult.ignored);
      b.flip(indexOf(b, words[0], 1));
      expect(b.flip(i), FlipResult.ignored);
      expect(b.flip(-1), FlipResult.ignored);
      expect(b.flip(99), FlipResult.ignored);
    });
  });
}
