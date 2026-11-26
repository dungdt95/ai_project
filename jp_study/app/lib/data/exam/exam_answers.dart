import 'package:jpack_core/jpack_core.dart';

/// Giá trị đáp án lưu trong nháp/`exam_attempts.answers_json`:
/// `int` (chỉ số phương án) với mcq/reading/listening; `List<int?>` (mảnh ở từng ô) với star_order.
/// Đáp án đúng luôn lấy từ [Question.correctAnswer] (DEV_RULES §2.1).
abstract final class ExamAnswers {
  /// Chỉ số được chọn (star_order: mảnh nằm ở ô ★); `null` = chưa trả lời.
  static int? chosen(Question q, Object? raw) {
    if (q is StarOrderQuestion) {
      final s = slots(q, raw);
      return s == null || q.starPosition < 0 || q.starPosition >= s.length ? null : s[q.starPosition];
    }
    return raw is int ? raw : null;
  }

  /// Các ô của star_order (`null` nếu [raw] không hợp lệ).
  static List<int?>? slots(StarOrderQuestion q, Object? raw) {
    if (raw is! List || raw.length != q.pieces.length) return null;
    final out = <int?>[];
    for (final e in raw) {
      if (e != null && (e is! int || e < 0 || e >= q.pieces.length)) return null;
      out.add(e as int?);
    }
    return out;
  }

  /// Đã trả lời: star_order phải đủ mọi ô; câu khác chỉ cần có lựa chọn.
  static bool isAnswered(Question q, Object? raw) {
    if (q is StarOrderQuestion) return slots(q, raw)?.every((e) => e != null) ?? false;
    return chosen(q, raw) != null;
  }

  /// Câu bỏ trống = sai; star_order đúng khi mảnh ở ô ★ đúng.
  static bool isCorrect(Question q, Object? raw) {
    final c = chosen(q, raw);
    return c != null && c == q.correctAnswer;
  }

  static int optionCount(Question q) => switch (q) {
    McqQuestion() => q.options.length,
    ReadingMcqQuestion() => q.options.length,
    ListeningMcqQuestion() => q.options.length,
    StarOrderQuestion() => q.pieces.length,
  };

  /// Chuẩn hoá giá trị đọc từ JSON; giá trị lạ -> `null` (bị bỏ).
  static Object? normalize(Question q, Object? raw) {
    if (q is StarOrderQuestion) return slots(q, raw);
    return raw is int && raw >= 0 && raw < optionCount(q) ? raw : null;
  }
}
