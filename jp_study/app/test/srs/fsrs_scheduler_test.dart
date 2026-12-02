import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/core/interval_format.dart';
import 'package:jpstudy/core/local_day.dart';
import 'package:jpstudy/data/srs/fsrs_scheduler.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';

final now = DateTime.utc(2026, 11, 26, 12);
final newCard = SrsCardState(dueAt: now.millisecondsSinceEpoch);

/// Đưa thẻ mới lên trạng thái ôn tập bằng cách bấm Tốt liên tục, mỗi lần tại đúng hạn.
SrsCardState graduate(SrsScheduler s, {int goods = 3}) {
  var card = newCard;
  var t = now;
  for (var i = 0; i < goods; i++) {
    card = s.review(card, SrsRating.good, t);
    t = DateTime.fromMillisecondsSinceEpoch(card.dueAt, isUtc: true);
  }
  return card;
}

void main() {
  // Tắt fuzz để kết quả xác định.
  final s = FsrsScheduler(enableFuzzing: false);

  test('thẻ mới: due_at tăng dần Again < Hard < Good < Easy', () {
    final due = [for (final r in SrsRating.all) s.review(newCard, r, now).dueAt];
    expect(due[0] < due[1] && due[1] < due[2] && due[2] < due[3], isTrue, reason: '$due');
    // Các mức đầu nằm trong bước học (phút), Easy ra thẳng khỏi bước học (ngày).
    expect(due[2] - now.millisecondsSinceEpoch, lessThan(const Duration(hours: 1).inMilliseconds));
    expect(due[3] - now.millisecondsSinceEpoch, greaterThanOrEqualTo(const Duration(days: 1).inMilliseconds));
  });

  test('thẻ đang ôn tập: due_at tăng dần Again < Hard < Good < Easy', () {
    final card = graduate(s);
    expect(card.state, SrsStates.review);
    final later = DateTime.fromMillisecondsSinceEpoch(card.dueAt, isUtc: true);
    final due = [for (final r in SrsRating.all) s.review(card, r, later).dueAt];
    expect(due[0] < due[1] && due[1] < due[2] && due[2] < due[3], isTrue, reason: '$due');
  });

  test('nhiều lượt Good: khoảng cách giữa các lần ôn tăng dần', () {
    var card = newCard;
    var t = now;
    final gaps = <int>[];
    for (var i = 0; i < 6; i++) {
      card = s.review(card, SrsRating.good, t);
      gaps.add(card.dueAt - t.millisecondsSinceEpoch);
      t = DateTime.fromMillisecondsSinceEpoch(card.dueAt, isUtc: true);
    }
    for (var i = 1; i < gaps.length; i++) {
      expect(gaps[i], greaterThan(gaps[i - 1]), reason: 'gaps=$gaps');
    }
    expect(card.state, SrsStates.review);
    expect(card.reps, 6);
    expect(card.stability, greaterThan(0));
    expect(card.difficulty, inInclusiveRange(1, 10));
  });

  test('Again ở thẻ ôn tập: lapses tăng, sang học lại; Again ở thẻ mới không tính lapse', () {
    final fresh = s.review(newCard, SrsRating.again, now);
    expect(fresh.lapses, 0);
    expect(fresh.state, SrsStates.learning);

    final card = graduate(s);
    expect(card.lapses, 0);
    final later = DateTime.fromMillisecondsSinceEpoch(card.dueAt, isUtc: true);
    final lapsed = s.review(card, SrsRating.again, later);
    expect(lapsed.lapses, 1);
    expect(lapsed.state, SrsStates.relearning);
    expect(lapsed.reps, card.reps + 1);
    expect(lapsed.lastReviewAt, later.millisecondsSinceEpoch);
    // Trạng thái lưu rồi dựng lại vẫn chạy tiếp được (map 2 chiều với cột srs_cards).
    final back = s.review(lapsed, SrsRating.good, later.add(const Duration(minutes: 10)));
    expect(back.state, SrsStates.review);
    expect(back.lapses, 1);
  });

  test('target_retention cao hơn -> khoảng ôn ngắn hơn', () {
    final high = FsrsScheduler(targetRetention: 0.97, enableFuzzing: false);
    final low = FsrsScheduler(targetRetention: 0.75, enableFuzzing: false);
    final a = graduate(high), b = graduate(low);
    expect(a.dueAt, lessThan(b.dueAt));
  });

  test('previewIntervals trả khoảng cho đủ 4 mức, tăng dần', () {
    final p = s.previewIntervals(newCard, now);
    expect(p.keys, SrsRating.all);
    expect(p[1]! < p[2]! && p[2]! < p[3]! && p[3]! < p[4]!, isTrue);
  });

  test('formatInterval', () {
    expect(formatInterval(const Duration(seconds: 20)), '< 1 phút');
    expect(formatInterval(const Duration(minutes: 10)), '10 phút');
    expect(formatInterval(const Duration(hours: 5)), '5 giờ');
    expect(formatInterval(const Duration(days: 3)), '3 ngày');
    expect(formatInterval(const Duration(days: 65)), '2 tháng');
    expect(formatInterval(const Duration(days: 730)), '2,0 năm');
  });

  test('localDayRangeMs theo múi giờ giả lập (+7h)', () {
    const off = Duration(hours: 7);
    // 18:00 UTC ngày 10 = 01:00 ngày 11 (giờ +7) -> ngày địa phương bắt đầu 17:00 UTC ngày 10.
    final r = localDayRangeMs(DateTime.utc(2026, 1, 10, 18), utcOffset: off);
    expect(r.start, DateTime.utc(2026, 1, 10, 17).millisecondsSinceEpoch);
    expect(r.end - r.start, const Duration(days: 1).inMilliseconds);
    // 16:59 UTC vẫn là ngày 10 địa phương, bắt đầu 17:00 UTC ngày 9.
    final r2 = localDayRangeMs(DateTime.utc(2026, 1, 10, 16, 59), utcOffset: off);
    expect(r2.start, DateTime.utc(2026, 1, 9, 17).millisecondsSinceEpoch);
  });
}
