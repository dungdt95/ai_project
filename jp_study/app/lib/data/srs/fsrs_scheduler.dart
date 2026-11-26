import 'package:fsrs/fsrs.dart' as fsrs;

import 'srs_scheduler.dart';

/// [SrsScheduler] dùng package `fsrs` 2.0.1 (FSRS-6).
///
/// Package không có trạng thái "mới": thẻ mới = `learning` với stability/difficulty null.
/// `reps`/`lapses` package không lưu nên tự đếm ở đây (lapse = bấm Quên khi thẻ đang ở trạng thái ôn tập).
class FsrsScheduler implements SrsScheduler {
  FsrsScheduler({double targetRetention = 0.9, bool enableFuzzing = true})
    : _scheduler = fsrs.Scheduler(desiredRetention: targetRetention, enableFuzzing: enableFuzzing);

  final fsrs.Scheduler _scheduler;

  @override
  SrsCardState review(SrsCardState card, int rating, DateTime now) {
    final nowUtc = now.toUtc();
    final result = _scheduler.reviewCard(_toFsrs(card), fsrs.Rating.fromValue(rating), reviewDateTime: nowUtc);
    final c = result.card;
    return SrsCardState(
      state: c.state.value,
      stability: c.stability ?? 0,
      difficulty: c.difficulty ?? 0,
      step: c.step ?? 0,
      reps: card.reps + 1,
      lapses: card.lapses + (card.state == SrsStates.review && rating == SrsRating.again ? 1 : 0),
      dueAt: c.due.millisecondsSinceEpoch,
      lastReviewAt: nowUtc.millisecondsSinceEpoch,
    );
  }

  static fsrs.Card _toFsrs(SrsCardState c) {
    final isNew = c.isNew;
    return fsrs.Card(
      cardId: 0,
      state: isNew ? fsrs.State.learning : fsrs.State.fromValue(c.state),
      // Trạng thái ôn tập không có bước; học/học lại cần bước hợp lệ.
      step: c.state == SrsStates.review ? null : c.step,
      stability: isNew ? null : c.stability,
      difficulty: isNew ? null : c.difficulty,
      due: DateTime.fromMillisecondsSinceEpoch(c.dueAt, isUtc: true),
      lastReview: c.lastReviewAt == null ? null : DateTime.fromMillisecondsSinceEpoch(c.lastReviewAt!, isUtc: true),
    );
  }
}
