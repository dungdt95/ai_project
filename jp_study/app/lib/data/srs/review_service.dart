import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/local_day.dart';
import '../content/content_repository.dart';
import '../notes/notes_repository.dart' show noteCardType;
import '../progress_db/progress_database.dart';
import 'session_planner.dart' as planner;
import 'srs_scheduler.dart';

/// Bộ lọc loại thẻ khi ôn.
enum ReviewTypeFilter {
  all('Tất cả', null),
  vocab('Từ vựng', 'vocab'),
  kanji('Kanji', 'kanji'),
  grammar('Ngữ pháp', 'grammar'),
  note('Sổ tay', 'note');

  const ReviewTypeFilter(this.label, this.type);

  final String label;
  final String? type;
}

/// Một thẻ trong hàng đợi ôn (kèm trạng thái hiện tại để tính khoảng ôn dự kiến).
class ReviewEntry {
  const ReviewEntry({required this.uid, required this.type, required this.state});

  final String uid;

  /// `vocab` | `kanji` | `grammar` (theo nội dung gói) hoặc `note` (sổ tay cá nhân).
  final String type;
  final SrsCardState state;
}

class ReviewQueue {
  const ReviewQueue({required this.due, required this.fresh});

  /// Thẻ đến hạn (state != mới, due_at <= now), sắp theo hạn.
  final List<ReviewEntry> due;

  /// Thẻ mới được phép học hôm nay (đã trừ phần đã học).
  final List<ReviewEntry> fresh;

  List<ReviewEntry> get all => [...due, ...fresh];
}

class ReviewCounts {
  const ReviewCounts({required this.due, required this.newToday});

  final int due, newToday;
}

/// Ôn tập SRS: dựng hàng đợi, ghi kết quả đánh giá, Cram Mode.
class ReviewService {
  ReviewService({
    required this.progress,
    required this.content,
    required this.clock,
    required this.scheduler,
    this.dailyNewCards = 20,
    this.utcOffset,
  });

  final ProgressDatabase progress;
  final ContentRepository content;
  final Clock clock;
  final SrsScheduler scheduler;
  final int dailyNewCards;

  /// Chỉ để test (giả lập múi giờ); null = múi giờ máy.
  final Duration? utcOffset;

  /// Số thẻ mới đã học lần đầu trong ngày địa phương hiện tại (đếm từ `review_logs`, bỏ qua cram).
  Future<int> newCardsLearnedToday() async {
    final day = localDayRangeMs(clock.now(), utcOffset: utcOffset);
    final t = progress.reviewLogs;
    final first = t.reviewedAt.min();
    final q = progress.selectOnly(t)
      ..addColumns([t.itemUid, first])
      ..where(t.isCram.equals(false))
      ..groupBy([t.itemUid], having: first.isBiggerOrEqualValue(day.start) & first.isSmallerThanValue(day.end));
    return (await q.get()).length;
  }

  /// Hàng đợi hôm nay. Chỉ thẻ có nội dung thuộc gói đang bật; thẻ mồ côi bị bỏ qua (không xoá).
  Future<ReviewQueue> buildQueue({ReviewTypeFilter filter = ReviewTypeFilter.all}) async {
    final types = await content.enabledItemTypes();
    final noteUids = await _noteUids();
    final cards = await progress.select(progress.srsCards).get();
    final now = clock.nowMs();
    final due = <ReviewEntry>[];
    final fresh = <(int, ReviewEntry)>[];
    for (final c in cards) {
      final type = c.itemType == noteCardType ? (noteUids.contains(c.itemUid) ? noteCardType : null) : types[c.itemUid];
      if (type == null) continue;
      final entry = ReviewEntry(uid: c.itemUid, type: type, state: _toState(c));
      if (c.state == SrsStates.newCard) {
        fresh.add((c.createdAt, entry));
      } else if (c.dueAt <= now) {
        due.add(entry);
      }
    }
    due.sort((a, b) {
      final d = a.state.dueAt.compareTo(b.state.dueAt);
      return d != 0 ? d : a.uid.compareTo(b.uid);
    });
    fresh.sort((a, b) {
      final d = a.$1.compareTo(b.$1);
      return d != 0 ? d : a.$2.uid.compareTo(b.$2.uid);
    });
    final remaining = (dailyNewCards - await newCardsLearnedToday()).clamp(0, dailyNewCards);
    bool keep(ReviewEntry e) => filter.type == null || e.type == filter.type;
    return ReviewQueue(
      due: due.where(keep).toList(),
      fresh: [
        for (final f in fresh)
          if (keep(f.$2)) f.$2,
      ].take(remaining).toList(),
    );
  }

  /// Thẻ cho một phiên (M6.6): đến hạn ưu tiên theo overdueRatio (thẻ sắp quên nhất trước), rồi thẻ mới; cắt còn
  /// [limit]. Chỉ chọn/sắp, KHÔNG ghi DB, KHÔNG đổi lịch.
  Future<List<ReviewEntry>> buildSession({int? limit, ReviewTypeFilter filter = ReviewTypeFilter.all}) async =>
      planner.selectSession(await buildQueue(filter: filter), clock.nowMs(), limit: limit);

  /// Thời gian trung vị mỗi thẻ (ms) từ 200 lượt ôn thật gần nhất; 12 s khi chưa có log.
  Future<int> medianCardDurationMs() async {
    final t = progress.reviewLogs;
    final q = progress.selectOnly(t)
      ..addColumns([t.durationMs])
      ..where(t.isCram.equals(false) & t.durationMs.isBiggerThanValue(0))
      ..orderBy([OrderingTerm.desc(t.reviewedAt)])
      ..limit(200);
    return planner.medianCardDurationMs([for (final r in await q.get()) r.read(t.durationMs)!]);
  }

  /// Số thẻ đến hạn + số thẻ mới còn được học hôm nay (cho Home).
  Future<ReviewCounts> counts() async {
    final q = await buildQueue();
    return ReviewCounts(due: q.due.length, newToday: q.fresh.length);
  }

  /// Đánh giá thẻ: cập nhật `srs_cards` + ghi `review_logs` trong 1 transaction. Trả trạng thái mới.
  Future<SrsCardState> review(String itemUid, int rating, {int durationMs = 0}) {
    if (rating < SrsRating.again || rating > SrsRating.easy) {
      throw ArgumentError.value(rating, 'rating', 'phải từ 1 đến 4');
    }
    return progress.transaction(() async {
      final row = await progress.getSrsCard(itemUid);
      if (row == null) throw StateError('Không có thẻ ôn tập $itemUid');
      final now = clock.now();
      final next = scheduler.review(_toState(row), rating, now);
      await (progress.update(progress.srsCards)..where((t) => t.itemUid.equals(itemUid))).write(
        SrsCardsCompanion(
          state: Value(next.state),
          stability: Value(next.stability),
          difficulty: Value(next.difficulty),
          step: Value(next.step),
          reps: Value(next.reps),
          lapses: Value(next.lapses),
          dueAt: Value(next.dueAt),
          lastReviewAt: Value(next.lastReviewAt),
        ),
      );
      await _log(itemUid, rating, now.millisecondsSinceEpoch, durationMs, isCram: false);
      return next;
    });
  }

  /// Cram Mode: thẻ (đã có trong `srs_cards`) thuộc bài/gói đang bật, bất kể hạn. Không đổi lịch.
  Future<List<ReviewEntry>> cramQueue({
    String? packId,
    String? lessonUid,
    ReviewTypeFilter filter = ReviewTypeFilter.all,
  }) async {
    final types = await content.enabledItemTypes(packId: packId, lessonUid: lessonUid);
    // Ghi chú cá nhân không thuộc gói/bài nào: chỉ vào Cram khi không giới hạn theo gói/bài.
    final noteUids = packId == null && lessonUid == null ? await _noteUids() : const <String>{};
    final cards = await progress.select(progress.srsCards).get();
    return [
      for (final c in cards)
        if ((c.itemType == noteCardType ? (noteUids.contains(c.itemUid) ? noteCardType : null) : types[c.itemUid])
            case final type? when filter.type == null || filter.type == type)
          ReviewEntry(uid: c.itemUid, type: type, state: _toState(c)),
    ]..sort((a, b) => a.uid.compareTo(b.uid));
  }

  /// `uid` của mọi ghi chú cá nhân (nội dung thẻ `note` lấy từ đây, không phụ thuộc gói bật/tắt).
  Future<Set<String>> _noteUids() async {
    final t = progress.personalNotes;
    final q = progress.selectOnly(t)..addColumns([t.uid]);
    return {for (final r in await q.get()) r.read(t.uid)!};
  }

  /// Cram KHÔNG ghi `srs_cards`. Quyết định: vẫn ghi `review_logs` với `is_cram = true` để thống kê
  /// công sức học (M5), nhưng không tính vào lịch ôn hay giới hạn thẻ mới/ngày (các truy vấn đó lọc `is_cram = 0`).
  Future<void> logCram(String itemUid, int rating, {int durationMs = 0}) =>
      _log(itemUid, rating, clock.nowMs(), durationMs, isCram: true);

  Future<void> _log(String uid, int rating, int at, int durationMs, {required bool isCram}) => progress
      .into(progress.reviewLogs)
      .insert(
        ReviewLogsCompanion.insert(
          itemUid: uid,
          rating: rating,
          reviewedAt: at,
          durationMs: Value(durationMs),
          isCram: Value(isCram),
        ),
      );

  static SrsCardState _toState(SrsCardRow r) => SrsCardState(
    state: r.state,
    stability: r.stability,
    difficulty: r.difficulty,
    step: r.step,
    reps: r.reps,
    lapses: r.lapses,
    dueAt: r.dueAt,
    lastReviewAt: r.lastReviewAt,
  );
}
