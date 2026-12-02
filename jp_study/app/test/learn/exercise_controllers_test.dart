import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/core/format.dart';
import 'package:jpstudy/features/exercises/exercise_controllers.dart';
import 'package:jpstudy/features/learn/flashcard_deck.dart';

// Câu mẫu n5s_q_p07: ここで [パン を 食べ ませんか] 。 ★ ở ô thứ 3 (chỉ số 2).
StarOrderQuestion starQ() => Question.fromJson({
  'uid': 'q',
  'exam_uid': null,
  'section_id': null,
  'mondai_index': 1,
  'order_index': 1,
  'question_type': 'star_order',
  'points': 1,
  'explanation_vi': 'gt',
  'linked_uids': <String>[],
  'prompt_prefix': 'ここで',
  'prompt_suffix': '。',
  'pieces': ['を', 'ませんか', '食べ', 'パン'],
  'star_position': 2,
  'correct_order': [3, 0, 2, 1],
}) as StarOrderQuestion;

McqQuestion mcqQ() => Question.fromJson({
  'uid': 'm',
  'exam_uid': null,
  'section_id': null,
  'mondai_index': 1,
  'order_index': 1,
  'question_type': 'mcq',
  'points': 1,
  'explanation_vi': 'gt',
  'linked_uids': <String>[],
  'prompt_jp': 'わたし（　）学生です。',
  'options': ['を', 'は', 'へ', 'で'],
  'correct_index': 1,
}) as McqQuestion;

void main() {
  group('McqController', () {
    test('chọn đúng / sai và khoá sau lần chọn đầu', () {
      final ok = McqController(mcqQ());
      expect(ok.answered, isFalse);
      expect(ok.select(1), isTrue);
      expect(ok.isCorrect, isTrue);
      expect(ok.select(0), isFalse, reason: 'đã trả lời thì khoá');
      expect(ok.selected, 1);

      final bad = McqController(mcqQ())..select(3);
      expect(bad.isCorrect, isFalse);
    });

    test('chỉ số ngoài phạm vi bị bỏ qua', () {
      final c = McqController(mcqQ());
      expect(c.select(-1), isFalse);
      expect(c.select(4), isFalse);
      expect(c.answered, isFalse);
    });
  });

  group('StarOrderController', () {
    test('đặt vào ô trống kế tiếp, gỡ ô, không đặt trùng', () {
      final c = StarOrderController(starQ());
      expect(c.place(3), isTrue);
      expect(c.place(0), isTrue);
      expect(c.slots, [3, 0, null, null]);
      expect(c.place(3), isFalse, reason: 'mảnh đã đặt');
      expect(c.remove(0), isTrue);
      expect(c.slots, [null, 0, null, null]);
      expect(c.place(2), isTrue, reason: 'vào ô trống đầu tiên (ô 0)');
      expect(c.slots, [2, 0, null, null]);
      expect(c.remove(3), isFalse, reason: 'ô trống không gỡ được');
    });

    test('chưa đủ 4 ô thì không chấm được', () {
      final c = StarOrderController(starQ())..place(3);
      expect(c.check(), isNull);
      expect(c.checked, isFalse);
    });

    test('đúng thứ tự -> đúng, hiện câu hoàn chỉnh', () {
      final c = StarOrderController(starQ());
      for (final p in [3, 0, 2, 1]) {
        c.place(p);
      }
      final r = c.check()!;
      expect(r.isCorrect, isTrue);
      expect(r.fullSentence, 'ここでパンを食べませんか。');
    });

    test('đúng khi mảnh ở ô ★ đúng, dù các ô khác sai (theo đặc tả §2.4)', () {
      // ★ ở ô 2 phải là 食べ (2). Ô 0/1/3 đảo lộn.
      final c = StarOrderController(starQ());
      for (final p in [0, 3, 2, 1]) {
        c.place(p);
      }
      expect(c.check()!.isCorrect, isTrue);
    });

    test('mảnh ở ô ★ sai -> sai; sau khi chấm khoá thao tác', () {
      final c = StarOrderController(starQ());
      for (final p in [3, 0, 1, 2]) {
        c.place(p);
      }
      final r = c.check()!;
      expect(r.isCorrect, isFalse);
      expect(r.fullSentence, 'ここでパンを食べませんか。', reason: 'luôn hiện câu đúng');
      expect(c.remove(0), isFalse);
      expect(c.place(0), isFalse);
      expect(c.check(), same(r));
    });

    test('dùng Question.correctAnswer làm đáp án', () {
      expect(starQ().correctAnswer, 2);
    });
  });

  test('ExerciseSession đếm đúng và kết thúc', () {
    final s = ExerciseSession([mcqQ(), starQ()]);
    expect(s.current, isA<McqQuestion>());
    s.record(true);
    expect(s.current, isA<StarOrderQuestion>());
    s.record(false);
    expect(s.finished, isTrue);
    expect(s.current, isNull);
    expect((s.correctCount, s.total), (1, 2));
    s.record(true);
    expect(s.correctCount, 1, reason: 'không ghi quá số câu');
  });

  test('FlashcardDeck: lật, sang thẻ về mặt trước, biên', () {
    final d = FlashcardDeck(2);
    expect(d.flipped, isFalse);
    d.flip();
    expect(d.flipped, isTrue);
    expect(d.previous(), isFalse);
    expect(d.next(), isTrue);
    expect((d.index, d.flipped), (1, false));
    expect(d.next(), isFalse);
    d.flip();
    d.flip();
    expect(d.flipped, isFalse);
  });

  test('formatPitch', () {
    expect(formatPitch(0), '[0]');
    expect(formatPitch(2), '[2]');
    expect(formatPitch(null), '');
  });
}
