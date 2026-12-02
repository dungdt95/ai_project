import 'package:jpack_core/jpack_core.dart';

import '../grammar/grammar_drill_ref.dart';
import '../progress_db/progress_database.dart' show MistakeRow;

/// Nguồn của một câu trong bộ đố offline.
enum BotSource {
  /// Câu trong Sổ lỗi sai (đúng → `markResolved`, sai → `recordWrong`, như luồng "làm lại").
  mistake,

  /// Mini-drill của mẫu ngữ pháp liên quan.
  grammarDrill,

  /// Thẻ hay quên (`lapses ≥ 2`) dạng "nghĩa của X là gì?".
  weakCard,
}

/// Một câu đố: [question] (câu của gói/quiz sinh lại) hoặc [drill] (mini-drill), đúng một trong hai.
class BotQuestion {
  const BotQuestion({required this.uid, required this.source, this.question, this.drill, this.mistakeRow})
    : assert((question == null) != (drill == null), 'cần đúng một trong question/drill');

  final String uid;
  final BotSource source;
  final Question? question;
  final GrammarDrillRef? drill;

  /// Chỉ có khi [source] = mistake.
  final MistakeRow? mistakeRow;

  String get explanation => question?.explanationVi ?? drill!.drill.explanationVi;

  /// Mô tả ngắn của câu (đưa vào lịch sử phiên). Ruby được giữ nguyên để hiển thị lại.
  String get promptText {
    final q = question;
    if (q != null) {
      return switch (q) {
        McqQuestion() => q.promptJp,
        ReadingMcqQuestion() => q.promptJp,
        ListeningMcqQuestion() => q.promptJp ?? 'Câu nghe hiểu',
        StarOrderQuestion() => '${q.promptPrefix}＿＿＿★＿＿${q.promptSuffix}',
      };
    }
    return switch (drill!.drill) {
      BuildDrill(:final vi) => 'Xếp câu: $vi',
      ClozeDrill(:final promptJp) => promptJp,
      SpotErrorDrill(:final sentenceChunks) => 'Tìm lỗi: ${sentenceChunks.join()}',
    };
  }
}

/// Giới hạn mỗi nhóm và tổng cộng của một bộ đố.
const maxBotMistakes = 6;
const maxBotDrills = 4;
const maxBotWeak = 4;
const maxBotQuestions = 12;

/// Chọn câu cho bộ đố theo thứ tự: lỗi sai → drill ngữ pháp liên quan → thẻ hay quên. Tất định: giữ nguyên thứ tự
/// đầu vào của từng nhóm, bỏ trùng `uid`, cắt theo giới hạn từng nhóm rồi theo tổng.
List<BotQuestion> selectBotQuestions({
  List<BotQuestion> mistakes = const [],
  List<BotQuestion> drills = const [],
  List<BotQuestion> weak = const [],
}) {
  final seen = <String>{};
  final out = <BotQuestion>[];
  void take(List<BotQuestion> from, int cap) {
    var n = 0;
    for (final q in from) {
      if (n >= cap || out.length >= maxBotQuestions) break;
      if (seen.add(q.uid)) {
        out.add(q);
        n++;
      }
    }
  }

  take(mistakes, maxBotMistakes);
  take(drills, maxBotDrills);
  take(weak, maxBotWeak);
  return out;
}

const _praises = [
  'Chính xác! Giỏi lắm!',
  'Đúng rồi! Tiếp tục nào!',
  'Tuyệt vời, đúng!',
  'Chuẩn luôn!',
  'Hay lắm, đúng rồi!',
];

/// Phản hồi của bot sau một câu trả lời.
class BotReply {
  const BotReply({required this.correct, required this.text});

  final bool correct;

  /// Lời khen (đúng) hoặc nhắc xem giải thích (sai).
  final String text;
}

/// Máy trạng thái hỏi → đáp → hỏi tiếp của bot đố offline. Không mạng, không DB, không Flutter.
/// Việc ghi Sổ lỗi sai do người gọi làm theo [BotQuestion.source].
class OfflineDrillBot {
  OfflineDrillBot(this.questions);

  final List<BotQuestion> questions;
  final List<bool> _results = [];
  bool _awaiting = true;
  bool _pendingCorrect = false;

  int get total => questions.length;
  int get index => _results.length;
  bool get finished => _results.length >= questions.length;
  int get correctCount => _results.where((r) => r).length;

  /// Câu đang chờ trả lời; `null` khi đã trả lời xong câu hiện tại (chờ [next]) hoặc đã hết.
  BotQuestion? get current => finished || !_awaiting ? null : questions[index];

  /// Câu vừa trả lời (đang chờ bấm "Câu tiếp").
  BotQuestion? get answered => finished || _awaiting ? null : questions[index];

  /// Câu vừa trả lời đúng hay sai (chỉ có nghĩa khi [answered] khác null).
  bool get answeredCorrectly => _pendingCorrect;

  /// Ghi kết quả câu hiện tại. Gọi sai thời điểm → [StateError].
  BotReply answer({required bool correct}) {
    if (finished || !_awaiting) throw StateError('Không có câu nào đang chờ trả lời');
    _awaiting = false;
    _pendingCorrect = correct;
    final i = index;
    return BotReply(
      correct: correct,
      text: correct ? _praises[i % _praises.length] : 'Chưa đúng. Xem giải thích rồi thử lại sau nhé.',
    );
  }

  /// Sang câu tiếp theo; `false` nếu đã hết (bộ đố kết thúc).
  bool next() {
    if (_awaiting || finished) return false;
    _results.add(_pendingCorrect);
    _awaiting = true;
    return !finished;
  }

  /// Lời tổng kết khi hết bộ đố.
  String summary() {
    if (total == 0) return 'Chưa có câu nào để đố. Hãy học thêm hoặc làm vài bài tập nhé!';
    final c = correctCount;
    final tail = c == total
        ? 'Hoàn hảo!'
        : (c * 2 >= total ? 'Khá tốt, cố thêm chút nữa nhé.' : 'Đừng nản, ôn lại rồi đố tiếp nào.');
    return 'Xong rồi! Bạn trả lời đúng $c/$total câu. $tail';
  }
}
