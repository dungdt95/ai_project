import '../../../domain/models/quiz_models.dart';

/// Đếm số lần chọn sai của một vòng (logic thuần, không phụ thuộc Flutter).
class AttemptTracker {
  /// Q11: sai từng này lần thì làm sáng đáp án đúng.
  static const hintAfterWrong = 2;

  int _wrong = 0;
  bool _solved = false;

  int get wrong => _wrong;
  bool get solved => _solved;

  /// Đúng ngay lần chọn đầu tiên.
  bool get firstTry => _wrong == 0;

  bool get showHint => !_solved && _wrong >= hintAfterWrong;

  void recordWrong() {
    if (!_solved) _wrong++;
  }

  void recordCorrect() => _solved = true;

  RoundOutcome get outcome => RoundOutcome(firstTry: firstTry);
}
