/// Lặp đoạn A–B khi luyện nghe (logic thuần).
class AbLoop {
  Duration? a, b;

  bool get isActive => a != null && b != null && b! > a!;

  /// Bấm lần 1 đặt A, lần 2 đặt B (phải sau A, nếu không thì đặt lại A), lần 3 xoá.
  void tapMark(Duration position) {
    if (a != null && b != null) {
      clear();
    } else if (a == null || position <= a!) {
      a = position;
    } else {
      b = position;
    }
  }

  void clear() {
    a = null;
    b = null;
  }

  /// Vị trí cần tua tới nếu [position] đã vượt B; `null` nếu không phải tua.
  Duration? seekTarget(Duration position) => isActive && position >= b! ? a : null;
}
