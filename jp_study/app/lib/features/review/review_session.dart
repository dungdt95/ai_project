import '../../core/clock.dart';
import '../../data/srs/review_service.dart';
import '../../data/srs/session_summary.dart';
import '../../data/srs/srs_scheduler.dart';

/// Diễn biến một phiên ôn (logic thuần, không Flutter): hàng đợi, đánh giá, đưa thẻ học dở quay lại.
class ReviewSession {
  ReviewSession({
    required this.service,
    required List<ReviewEntry> entries,
    required this.clock,
    this.cram = false,
    this.requeueWithin = const Duration(minutes: 20),
  }) : _queue = List.of(entries),
       total = entries.length;

  final ReviewService service;
  final Clock clock;

  /// Cram: không đổi lịch SRS (chỉ log `is_cram`), "Quên" đưa thẻ về cuối hàng đợi.
  final bool cram;

  /// Thẻ vừa đánh giá mà hạn mới nằm trong khoảng này (đang trong bước học) được đưa lại cuối hàng đợi.
  final Duration requeueWithin;
  final List<ReviewEntry> _queue;

  /// Số thẻ lúc bắt đầu phiên.
  final int total;
  int reviewed = 0;

  /// Combo, % nhớ, thời gian của phiên (chỉ hiển thị, không lưu DB).
  final stats = SessionStatsCollector();

  ReviewEntry? get current => _queue.isEmpty ? null : _queue.first;
  int get remaining => _queue.length;
  bool get finished => _queue.isEmpty;

  /// Khoảng ôn dự kiến cho 4 nút của thẻ hiện tại.
  Map<int, Duration> intervals(ReviewEntry e) => service.scheduler.previewIntervals(e.state, clock.now());

  Future<void> rate(int rating, {int durationMs = 0}) async {
    final e = _queue.first;
    if (cram) {
      await service.logCram(e.uid, rating, durationMs: durationMs);
      _queue.removeAt(0);
      if (rating == SrsRating.again) _queue.add(e);
    } else {
      final next = await service.review(e.uid, rating, durationMs: durationMs);
      _queue.removeAt(0);
      if (next.dueAt - clock.nowMs() <= requeueWithin.inMilliseconds) {
        _queue.add(ReviewEntry(uid: e.uid, type: e.type, state: next));
      }
    }
    reviewed++;
    lastMilestone = stats.add(rating, durationMs);
  }

  /// Mốc combo vừa chạm ở lượt chấm gần nhất (null nếu không).
  int? lastMilestone;
}
