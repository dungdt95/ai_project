import 'package:jpack_core/jpack_core.dart';

/// Controller thuần (không Flutter) cho bài tập ngữ pháp: giữ trạng thái chọn và chấm.
/// Đáp án đúng luôn lấy từ [Question.correctAnswer] (DEV_RULES §2.1).

/// `mcq`: chọn một phương án -> chấm ngay, khoá lại.
class McqController {
  McqController(this.question);

  final McqQuestion question;
  int? _selected;

  int? get selected => _selected;
  bool get answered => _selected != null;
  bool get isCorrect => _selected != null && _selected == question.correctAnswer;

  /// Chọn phương án [index]; bỏ qua nếu đã trả lời hoặc ngoài phạm vi. Trả `true` nếu nhận.
  bool select(int index) {
    if (answered || index < 0 || index >= question.options.length) return false;
    _selected = index;
    return true;
  }
}

/// Kết quả chấm `star_order`.
class StarOrderResult {
  const StarOrderResult({required this.isCorrect, required this.fullSentence});

  /// Đúng khi mảnh nằm ở ô ★ là đáp án đúng.
  final bool isCorrect;

  /// Câu hoàn chỉnh đúng theo `correct_order` (kèm phần đầu/cuối câu).
  final String fullSentence;
}

/// `star_order`: 4 ô trống; chạm mảnh để đặt vào ô trống kế tiếp, chạm ô để gỡ.
class StarOrderController {
  StarOrderController(this.question) : _slots = List<int?>.filled(question.pieces.length, null);

  final StarOrderQuestion question;
  final List<int?> _slots;
  StarOrderResult? _result;

  /// Mảnh (chỉ số trong `pieces`) ở từng ô; `null` = ô trống.
  List<int?> get slots => List.unmodifiable(_slots);
  StarOrderResult? get result => _result;
  bool get checked => _result != null;
  bool get isFull => _slots.every((s) => s != null);

  /// Mảnh chưa được đặt vào ô nào.
  bool isPlaced(int piece) => _slots.contains(piece);

  /// Đặt mảnh vào ô trống đầu tiên. Trả `false` nếu đã chấm, hết ô trống hoặc mảnh đã đặt.
  bool place(int piece) {
    if (checked || piece < 0 || piece >= question.pieces.length || isPlaced(piece)) return false;
    final i = _slots.indexOf(null);
    if (i < 0) return false;
    _slots[i] = piece;
    return true;
  }

  /// Gỡ mảnh khỏi ô [slot]. Trả `false` nếu đã chấm hoặc ô đang trống.
  bool remove(int slot) {
    if (checked || slot < 0 || slot >= _slots.length || _slots[slot] == null) return false;
    _slots[slot] = null;
    return true;
  }

  /// Chấm: chỉ khi đã điền đủ 4 ô; ngược lại trả `null`.
  StarOrderResult? check() {
    if (checked) return _result;
    if (!isFull) return null;
    final atStar = _slots[question.starPosition];
    return _result = StarOrderResult(
      isCorrect: atStar != null && atStar == question.correctAnswer,
      fullSentence: fullSentence,
    );
  }

  /// Câu đúng: `prompt_prefix` + các mảnh theo `correct_order` + `prompt_suffix`.
  String get fullSentence =>
      '${question.promptPrefix}${question.correctOrder.map((i) => question.pieces[i]).join()}${question.promptSuffix}';
}

/// Tổng kết một lượt làm bài. Tổng quát theo kiểu phần tử [T] (câu hỏi gói, hoặc mục luyện tập trộn câu hỏi/mini-drill).
class ExerciseSession<T> {
  ExerciseSession(this.questions);

  final List<T> questions;
  final List<bool> _results = [];

  int get index => _results.length;
  bool get finished => _results.length >= questions.length;
  T? get current => finished ? null : questions[index];
  int get correctCount => _results.where((r) => r).length;
  int get total => questions.length;

  void record(bool correct) {
    if (!finished) _results.add(correct);
  }
}
