import 'dart:convert';

import 'package:jpack_core/jpack_core.dart' show stripRubyLenient;

/// Ngữ cảnh học gửi cùng câu hỏi (kế hoạch §1.3). Thuần Dart: chỉ nhận CHỮ đã lấy sẵn, không có uid nội bộ,
/// đường dẫn file, email hay ghi chú cá nhân nên không thể lọt ra ngoài (DEV_RULES §9.5).
const maxContextChars = 4000;
const maxContextField = 300;
const maxWeakItems = 10;
const maxRecentMistakes = 5;

/// Mục được đính kèm theo điểm vào của phiên.
sealed class ChatAttachment {
  const ChatAttachment();

  Map<String, Object?> toJson(String Function(String) clip, {required bool compact});
}

class GrammarAttachment extends ChatAttachment {
  const GrammarAttachment({
    required this.pattern,
    required this.meaning,
    this.usage,
    this.compare,
    this.examples = const [],
  });

  final String pattern, meaning;
  final String? usage, compare;

  /// Cặp (tiếng Nhật, tiếng Việt); chỉ 2 ví dụ đầu được gửi.
  final List<({String jp, String vi})> examples;

  @override
  Map<String, Object?> toJson(String Function(String) clip, {required bool compact}) => {
    'type': 'grammar',
    'pattern': clip(pattern),
    'meaning': clip(meaning),
    if (usage != null && usage!.trim().isNotEmpty) 'usage': clip(usage!),
    if (compare != null && compare!.trim().isNotEmpty) 'compare': clip(compare!),
    if (examples.isNotEmpty)
      'examples': [
        for (final e in examples.take(compact ? 1 : 2)) {'jp': clip(e.jp), 'vi': clip(e.vi)},
      ],
  };
}

class QuestionAttachment extends ChatAttachment {
  const QuestionAttachment({
    required this.prompt,
    this.options = const [],
    this.correct,
    this.chosen,
    this.explanation,
    this.script,
  });

  final String prompt;
  final List<String> options;

  /// Đáp án đúng và đáp án người dùng đã chọn (dạng chữ).
  final String? correct, chosen;
  final String? explanation, script;

  @override
  Map<String, Object?> toJson(String Function(String) clip, {required bool compact}) => {
    'type': 'question',
    'prompt': clip(prompt),
    if (options.isNotEmpty) 'options': [for (final o in options.take(6)) clip(o)],
    if (correct != null) 'correct_answer': clip(correct!),
    if (chosen != null) 'user_answer': clip(chosen!),
    if (explanation != null && explanation!.trim().isNotEmpty) 'explanation': clip(explanation!),
    if (script != null && script!.trim().isNotEmpty && !compact) 'script': clip(script!),
  };
}

/// Mục đang luyện ở Sentence Coach (từ vựng hoặc mẫu ngữ pháp). Không có uid.
class PracticeAttachment extends ChatAttachment {
  const PracticeAttachment({
    required this.kind,
    required this.text,
    required this.meaning,
    this.reading,
    this.usage,
    this.example,
  });

  /// `vocab` hoặc `grammar`.
  final String kind;
  final String text, meaning;
  final String? reading, usage;
  final ({String jp, String vi})? example;

  @override
  Map<String, Object?> toJson(String Function(String) clip, {required bool compact}) => {
    'type': 'practice_item',
    'kind': kind,
    'text': clip(text),
    if (reading != null && reading!.trim().isNotEmpty) 'reading': clip(reading!),
    'meaning': clip(meaning),
    if (usage != null && usage!.trim().isNotEmpty) 'usage': clip(usage!),
    if (example != null && !compact) 'example': {'jp': clip(example!.jp), 'vi': clip(example!.vi)},
  };
}

/// Kịch bản Kaiwa đang diễn (dạng chữ, không có id).
class ScenarioAttachment extends ChatAttachment {
  const ScenarioAttachment({required this.title, required this.level, required this.botRole, required this.goal});

  final String title, level, botRole, goal;

  @override
  Map<String, Object?> toJson(String Function(String) clip, {required bool compact}) => {
    'type': 'kaiwa_scenario',
    'title': clip(title),
    'level': level,
    'bot_role': clip(botRole),
    'learner_goal': clip(goal),
  };
}

/// Một thẻ học viên hay quên.
class WeakItem {
  const WeakItem({required this.text, required this.meaning, required this.lapses});

  final String text, meaning;
  final int lapses;
}

class ChatContextInput {
  const ChatContextInput({
    required this.level,
    this.attachment,
    this.weakItems = const [],
    this.recentMistakes = const [],
  });

  final String level;
  final ChatAttachment? attachment;

  /// Đã sắp theo `lapses` giảm dần.
  final List<WeakItem> weakItems;

  /// Câu sai chưa giải quyết, mới nhất trước (đã là chữ).
  final List<String> recentMistakes;
}

/// Chuẩn hoá một chuỗi gửi đi: bỏ ruby, gộp khoảng trắng, cắt còn [max] ký tự (thêm `…`).
String clipField(String s, int max) {
  final t = stripRubyLenient(s).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.length <= max) return t;
  return '${t.substring(0, max - 1)}…';
}

/// JSON gọn đưa vào system prompt. [sendWeak] = false thì KHÔNG có `weak_items`/`recent_mistakes`.
/// Luôn ≤ [maxChars] ký tự: nếu dài hơn thì lần lượt bỏ bớt thẻ yếu/lỗi sai, rút gọn ví dụ, rồi cắt ngắn từng trường.
String buildContextJson(ChatContextInput input, {required bool sendWeak, int maxChars = maxContextChars}) {
  String encode({
    required int field,
    required int weak,
    required int mistakes,
    required bool compact,
    bool att = true,
  }) {
    String clip(String s) => clipField(s, field);
    final map = <String, Object?>{
      'jlpt_level': input.level,
      if (att && input.attachment != null) 'attached': input.attachment!.toJson(clip, compact: compact),
      if (sendWeak && weak > 0 && input.weakItems.isNotEmpty)
        'weak_items': [
          for (final w in input.weakItems.take(weak))
            {'item': clip(w.text), 'meaning': clip(w.meaning), 'lapses': w.lapses},
        ],
      if (sendWeak && mistakes > 0 && input.recentMistakes.isNotEmpty)
        'recent_mistakes': [for (final m in input.recentMistakes.take(mistakes)) clip(m)],
    };
    return jsonEncode(map);
  }

  final steps = <String Function()>[
    () => encode(field: maxContextField, weak: maxWeakItems, mistakes: maxRecentMistakes, compact: false),
    () => encode(field: maxContextField, weak: 5, mistakes: 2, compact: true),
    () => encode(field: maxContextField, weak: 0, mistakes: 0, compact: true),
    () => encode(field: 200, weak: 0, mistakes: 0, compact: true),
    () => encode(field: 120, weak: 0, mistakes: 0, compact: true),
    () => encode(field: 60, weak: 0, mistakes: 0, compact: true),
    () => encode(field: 30, weak: 0, mistakes: 0, compact: true),
  ];
  for (final step in steps) {
    final s = step();
    if (s.length <= maxChars) return s;
  }
  final bare = encode(field: 30, weak: 0, mistakes: 0, compact: true, att: false);
  return bare.length <= maxChars ? bare : jsonEncode({'jlpt_level': input.level});
}
