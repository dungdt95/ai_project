import 'dart:math';

import 'package:jpack_core/jpack_core.dart';

import 'quiz_item.dart';

/// Kiểu câu Quick Quiz. [id] nằm trong uid câu: `quiz:<id>:<item_uid>`.
enum QuizKind {
  meaningToWord('meaning_word', 'Nghĩa → Từ'),
  wordToMeaning('word_meaning', 'Từ → Nghĩa'),
  wordToReading('word_reading', 'Đọc Kanji / từ');

  const QuizKind(this.id, this.label);

  final String id;
  final String label;

  static QuizKind? fromId(String id) {
    for (final k in values) {
      if (k.id == id) return k;
    }
    return null;
  }
}

/// uid câu quiz: `quiz:<kiểu>:<item_uid>`.
String quizQuestionUid(QuizKind kind, String itemUid) => 'quiz:${kind.id}:$itemUid';

/// Tách uid câu quiz; `null` nếu không phải dạng quiz.
({QuizKind kind, String itemUid})? parseQuizQuestionUid(String uid) {
  final parts = uid.split(':');
  if (parts.length < 3 || parts.first != 'quiz') return null;
  final kind = QuizKind.fromId(parts[1]);
  if (kind == null) return null;
  return (kind: kind, itemUid: parts.sublist(2).join(':'));
}

/// Nguồn không đủ mục để sinh câu; [message] là thông báo tiếng Việt hiển thị cho người dùng.
class QuizNotEnoughItems implements Exception {
  const QuizNotEnoughItems(this.message);

  final String message;

  @override
  String toString() => message;
}

class QuizBuild {
  const QuizBuild({required this.questions, required this.requested});

  final List<McqQuestion> questions;
  final int requested;
}

/// Sinh câu `mcq` 4 lựa chọn từ các [QuizItem]. Đáp án nhiễu cùng loại (vocab/kanji) với mục đúng,
/// khác đáp án đúng và khác nhau đôi một. [random] truyền vào để test lặp lại được.
class QuizGenerator {
  QuizGenerator([Random? random]) : _rng = random ?? Random();

  final Random _rng;

  static const _optionCount = 4;

  QuizBuild build(List<QuizItem> items, QuizKind kind, int count) {
    final eligible = [
      for (final i in items)
        if (_hasEnoughDistractors(i, items, kind)) i,
    ]..shuffle(_rng);
    if (eligible.isEmpty) {
      throw const QuizNotEnoughItems(
        'Gói nguồn chưa đủ 4 mục khác nhau để tạo câu hỏi. Hãy chọn thêm gói hoặc kiểu câu khác.',
      );
    }
    final picked = eligible.take(count).toList();
    return QuizBuild(
      questions: [for (var n = 0; n < picked.length; n++) _make(picked[n], items, kind, order: n + 1)],
      requested: count,
    );
  }

  /// Dựng lại câu quiz cho một mục (Mistake Bank): đáp án nhiễu được chọn lại. `null` nếu không đủ mục.
  McqQuestion? rebuild(QuizItem item, List<QuizItem> pool, QuizKind kind) =>
      _hasEnoughDistractors(item, pool, kind) ? _make(item, pool, kind, order: 1) : null;

  // ----------------------------------------------------------------- nội bộ
  static String? _answer(QuizItem i, QuizKind k) => switch (k) {
    QuizKind.meaningToWord => i.word,
    QuizKind.wordToMeaning => i.meaning,
    QuizKind.wordToReading => i.reading,
  };

  /// Văn bản không được xuất hiện trong đáp án nhiễu (đáp án đúng + mọi cách đọc hợp lệ).
  static Set<String> _forbidden(QuizItem i, QuizKind k) {
    final a = _answer(i, k)!;
    return k == QuizKind.wordToReading ? {a, ...i.readings} : {a};
  }

  /// Văn bản đáp án nhiễu khả dụng cho [item] (khác nhau, cùng loại, khác đáp án đúng).
  static List<String> _distractorTexts(QuizItem item, List<QuizItem> pool, QuizKind kind) {
    final forbidden = _forbidden(item, kind);
    final out = <String>{};
    for (final o in pool) {
      if (o.uid == item.uid || o.type != item.type) continue;
      final a = _answer(o, kind);
      if (a != null && a.trim().isNotEmpty && !forbidden.contains(a)) out.add(a);
    }
    return out.toList();
  }

  static bool _hasEnoughDistractors(QuizItem item, List<QuizItem> pool, QuizKind kind) {
    final a = _answer(item, kind);
    if (a == null || a.trim().isEmpty) return false;
    return _distractorTexts(item, pool, kind).length >= _optionCount - 1;
  }

  McqQuestion _make(QuizItem item, List<QuizItem> pool, QuizKind kind, {required int order}) {
    final correct = _answer(item, kind)!;
    final distractors = _distractorTexts(item, pool, kind)..shuffle(_rng);
    final options = [correct, ...distractors.take(_optionCount - 1)]..shuffle(_rng);
    final prompt = switch (kind) {
      QuizKind.meaningToWord => 'Chọn từ có nghĩa: ${item.meaning}',
      QuizKind.wordToMeaning => 'Nghĩa của 「${item.word}」 là gì?',
      QuizKind.wordToReading => 'Cách đọc của 「${item.word}」 là gì?',
    };
    final reading = item.reading == null ? '' : '（${item.reading}）';
    return Question.fromJson({
      'uid': quizQuestionUid(kind, item.uid),
      'exam_uid': null,
      'section_id': null,
      'mondai_index': 1,
      'order_index': order,
      'question_type': 'mcq',
      'points': 1,
      'explanation_vi': '${item.word}$reading: ${item.meaning}',
      'linked_uids': [item.uid],
      'prompt_jp': prompt,
      'options': options,
      'correct_index': options.indexOf(correct),
    }) as McqQuestion;
  }
}
