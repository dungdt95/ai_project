import 'dart:math';

import 'package:jpack_core/jpack_core.dart';

/// uid câu chia thể (kế hoạch §2.4): `conj:<vocab_uid>:<form>`. Không phải mục của gói nên không có thẻ SRS riêng;
/// `linked_uids` luôn là `[vocab_uid]`.
String conjQuestionUid(String vocabUid, ConjForm form) => 'conj:$vocabUid:${form.id}';

/// Tách uid câu chia thể; `null` nếu không đúng dạng. Dùng `lastIndexOf` vì uid từ có thể chứa dấu `:`.
({String vocabUid, ConjForm form})? parseConjQuestionUid(String uid) {
  if (!uid.startsWith('conj:')) return null;
  final rest = uid.substring(5);
  final i = rest.lastIndexOf(':');
  if (i <= 0) return null;
  final form = ConjForm.fromId(rest.substring(i + 1));
  return form == null ? null : (vocabUid: rest.substring(0, i), form: form);
}

/// Từ vựng đủ điều kiện chia thể (đã phân nhóm từ `pos`).
class ConjWord {
  const ConjWord({required this.vocabUid, required this.word, required this.meaning, required this.cls});

  final String vocabUid, word, meaning;
  final WordClass cls;

  /// Dựng từ dữ liệu từ vựng; `null` nếu `pos` không phải động/tính từ hoặc từ không chia được theo nhóm.
  static ConjWord? tryCreate({
    required String vocabUid,
    required String word,
    required String meaning,
    required String? pos,
  }) {
    final cls = wordClassFromPos(pos, word: word);
    if (cls == null || conjugate(word, cls, conjFormsFor(cls).first) == null) return null;
    return ConjWord(vocabUid: vocabUid, word: word, meaning: meaning, cls: cls);
  }

  /// Các thể thật sự chia được (ある không có thể khả năng...).
  List<ConjForm> get forms => [
    for (final f in conjFormsFor(cls))
      if (conjugate(word, cls, f) != null) f,
  ];
}

/// Chữ gốc hiển thị trong câu hỏi: động từ → thể ます (đề bài M9.4); riêng khi hỏi chính thể ます thì hiện thể từ
/// điển để câu hỏi không lộ đáp án. Tính từ → thể từ điển.
String conjBaseText(ConjWord w, ConjForm form) {
  if (w.cls.isVerb && form != ConjForm.masu) return conjugate(w.word, w.cls, ConjForm.masu) ?? w.word;
  return w.word;
}

/// Câu `mcq` 4 lựa chọn: `書きます → Thể て ?`. Đáp án nhiễu từ [conjugationDistractors] (tất định theo từ+thể),
/// thứ tự lựa chọn xáo bằng [random]. `null` nếu từ không chia được thể [form].
McqQuestion? buildConjQuestion(ConjWord w, ConjForm form, {required Random random, int order = 1}) {
  final correct = conjugate(w.word, w.cls, form);
  if (correct == null) return null;
  final distractors = conjugationDistractors(w.word, w.cls, form);
  if (distractors.length < 3) return null;
  final options = [correct, ...distractors]..shuffle(random);
  final base = conjBaseText(w, form);
  return Question.fromJson({
    'uid': conjQuestionUid(w.vocabUid, form),
    'exam_uid': null,
    'section_id': null,
    'mondai_index': 1,
    'order_index': order,
    'question_type': 'mcq',
    'points': 1,
    'explanation_vi': '${w.word} (${w.meaning}) → ${form.label}: $correct',
    'linked_uids': [w.vocabUid],
    'prompt_jp': '$base → ${form.label} ?',
    'options': options,
    'correct_index': options.indexOf(correct),
  }) as McqQuestion;
}

/// Phiên Chia thể 60 giây (thuần): chọn ngẫu nhiên (có thể tái lập qua [random]) một cặp (từ, thể) cho mỗi câu,
/// không lặp liền kề. Giờ do `TimedRound` quản. Điểm = số câu đúng; `answered` lưu làm `max_score`.
class ConjBlitzGame {
  ConjBlitzGame({required Iterable<ConjWord> words, Set<ConjForm> forms = const {}, required this.random})
    : _pairs = [
        for (final w in words)
          for (final f in w.forms)
            if (forms.isEmpty || forms.contains(f)) (w, f),
      ];

  final Random random;
  final List<(ConjWord, ConjForm)> _pairs;
  String? _lastUid;
  int _score = 0, _answered = 0;
  final _wrong = <String>[];

  /// Có ít nhất một câu hỏi sinh được.
  bool get hasQuestions => _pairs.isNotEmpty;
  int get score => _score;
  int get answered => _answered;
  List<String> get wrongUids => List.unmodifiable(_wrong);

  /// Câu kế tiếp (không trùng câu vừa rồi nếu còn lựa chọn khác); `null` nếu không có cặp nào.
  McqQuestion? next() {
    if (_pairs.isEmpty) return null;
    for (var tries = 0; tries < 8; tries++) {
      final (w, f) = _pairs[random.nextInt(_pairs.length)];
      if (_pairs.length > 1 && conjQuestionUid(w.vocabUid, f) == _lastUid) continue;
      final q = buildConjQuestion(w, f, random: random);
      if (q != null) {
        _lastUid = q.uid;
        return q;
      }
    }
    return null;
  }

  /// Ghi kết quả một câu đã trả lời.
  void record(String questionUid, {required bool correct}) {
    _answered++;
    if (correct) {
      _score++;
    } else {
      _wrong.add(questionUid);
    }
  }
}

/// `scope_key` của kỷ lục Chia thể: `all` hoặc theo thể đã lọc (`form:te`, `forms:ta,te`).
String conjScopeKey(Set<ConjForm> forms) {
  if (forms.isEmpty) return 'all';
  final ids = [for (final f in forms) f.id]..sort();
  return ids.length == 1 ? 'form:${ids.first}' : 'forms:${ids.join(',')}';
}
