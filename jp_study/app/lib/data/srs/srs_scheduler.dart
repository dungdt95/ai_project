/// Trạng thái học của thẻ (khớp cột bảng `srs_cards`).
/// `state`: 0 = mới, 1 = đang học, 2 = ôn tập, 3 = học lại.
class SrsCardState {
  const SrsCardState({
    this.state = SrsStates.newCard,
    this.stability = 0,
    this.difficulty = 0,
    this.step = 0,
    this.reps = 0,
    this.lapses = 0,
    required this.dueAt,
    this.lastReviewAt,
  });

  final int state;
  final double stability, difficulty;
  final int step, reps, lapses;

  /// Epoch ms UTC.
  final int dueAt;
  final int? lastReviewAt;

  bool get isNew => state == SrsStates.newCard;
}

abstract final class SrsStates {
  static const newCard = 0;
  static const learning = 1;
  static const review = 2;
  static const relearning = 3;
}

/// Điểm đánh giá 1–4.
abstract final class SrsRating {
  static const again = 1;
  static const hard = 2;
  static const good = 3;
  static const easy = 4;
  static const all = [again, hard, good, easy];
}

/// Thuật toán lập lịch ôn tập (DEV_RULES §2.5). Thuần: không chạm DB, không đọc đồng hồ.
abstract interface class SrsScheduler {
  /// Trạng thái mới của [card] sau khi đánh giá [rating] (1–4) tại [now] (UTC).
  SrsCardState review(SrsCardState card, int rating, DateTime now);
}

extension SrsSchedulerPreview on SrsScheduler {
  /// Khoảng thời gian dự kiến tới lần ôn kế tiếp cho từng mức đánh giá (hiện trên 4 nút).
  Map<int, Duration> previewIntervals(SrsCardState card, DateTime now) => {
    for (final r in SrsRating.all) r: Duration(milliseconds: review(card, r, now).dueAt - now.millisecondsSinceEpoch),
  };
}
