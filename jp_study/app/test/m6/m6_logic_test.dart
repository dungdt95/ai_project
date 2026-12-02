import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/feedback/feedback_service.dart';
import 'package:jpstudy/data/gamification/combo_tracker.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';
import 'package:jpstudy/data/srs/review_service.dart';
import 'package:jpstudy/data/srs/session_planner.dart';
import 'package:jpstudy/data/srs/session_summary.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';

const _day = 86400000;
const _now = 100 * _day;

ReviewEntry entry(String uid, {required int dueAt, double stability = 0, int state = SrsStates.review}) => ReviewEntry(
  uid: uid,
  type: 'vocab',
  state: SrsCardState(state: state, stability: stability, dueAt: dueAt),
);

void main() {
  group('ComboTracker (M6.3)', () {
    test('tăng khi Khó/Tốt/Dễ, reset khi Quên, ghi max', () {
      final c = ComboTracker();
      for (final r in [SrsRating.hard, SrsRating.good, SrsRating.easy]) {
        c.recordRating(r);
      }
      expect((c.current, c.max), (3, 3));
      c.recordRating(SrsRating.again);
      expect((c.current, c.max), (0, 3));
      c.recordRating(SrsRating.good);
      expect((c.current, c.max), (1, 3));
    });

    test('mốc 5, 10, 15 trả đúng số combo; giữa chừng trả null', () {
      final c = ComboTracker();
      final milestones = [for (var i = 0; i < 16; i++) c.recordRating(SrsRating.good)];
      expect(milestones.whereType<int>(), [5, 10, 15]);
      expect(milestones[4], 5);
      expect(milestones[3], isNull);
    });

    test('reset giữa chừng thì phải đếm lại từ đầu mới tới mốc', () {
      final c = ComboTracker();
      for (var i = 0; i < 4; i++) {
        c.record(positive: true);
      }
      c.record(positive: false);
      expect(c.record(positive: true), isNull);
      expect(c.current, 1);
    });

    test('Dễ không được thưởng riêng: Khó và Dễ cùng tăng 1', () {
      final a = ComboTracker()..recordRating(SrsRating.hard);
      final b = ComboTracker()..recordRating(SrsRating.easy);
      expect(a.current, b.current);
    });
  });

  group('overdueRatio / prioritizeDue (M6.6)', () {
    test('tỉ lệ = số ngày trễ / max(stability, 1)', () {
      expect(overdueRatio(entry('a', dueAt: _now - 4 * _day, stability: 2), _now), 2.0);
      expect(overdueRatio(entry('a', dueAt: _now - 4 * _day, stability: 0.2), _now), 4.0);
      expect(overdueRatio(entry('a', dueAt: _now + _day, stability: 1), _now), -1.0);
    });

    test('thẻ sắp quên nhất (tỉ lệ cao) lên trước, dù hạn muộn hơn', () {
      final stable = entry('stable', dueAt: _now - 10 * _day, stability: 100); // 0,1
      final fragile = entry('fragile', dueAt: _now - 1 * _day, stability: 1); // 1,0
      expect(
        [
          for (final e in prioritizeDue([stable, fragile], _now)) e.uid,
        ],
        ['fragile', 'stable'],
      );
    });

    test('hoà tỉ lệ: due_at sớm hơn trước; hoà nữa: uid', () {
      final a = entry('b', dueAt: _now - 2 * _day, stability: 2); // 1,0
      final b = entry('a', dueAt: _now - 1 * _day, stability: 1); // 1,0
      final c = entry('c', dueAt: _now - 1 * _day, stability: 1); // 1,0
      expect(
        [
          for (final e in prioritizeDue([c, b, a], _now)) e.uid,
        ],
        ['b', 'a', 'c'],
      );
    });

    test('không đổi danh sách đầu vào', () {
      final list = [entry('x', dueAt: _now - _day), entry('y', dueAt: _now - 5 * _day)];
      prioritizeDue(list, _now);
      expect(list.first.uid, 'x');
    });
  });

  group('selectSession', () {
    ReviewQueue queue(int due, int fresh) => ReviewQueue(
      due: [for (var i = 0; i < due; i++) entry('d$i', dueAt: _now - (i + 1) * _day, stability: 1)],
      fresh: [for (var i = 0; i < fresh; i++) entry('n$i', dueAt: _now, state: SrsStates.newCard)],
    );

    test('thẻ đến hạn trước, thẻ mới sau; không limit = tất cả', () {
      final s = selectSession(queue(3, 2), _now);
      expect([for (final e in s) e.uid], ['d2', 'd1', 'd0', 'n0', 'n1']);
    });

    test('limit cắt bớt; đủ thẻ đến hạn thì không có thẻ mới', () {
      final s = selectSession(queue(10, 5), _now, limit: quickSessionSize);
      expect(s, hasLength(8));
      expect(s.every((e) => e.uid.startsWith('d')), isTrue);
    });

    test('thiếu thẻ đến hạn thì bù bằng thẻ mới', () {
      final s = selectSession(queue(3, 10), _now, limit: 8);
      expect([for (final e in s) e.uid].where((u) => u.startsWith('n')), hasLength(5));
    });

    test('limit lớn hơn số thẻ / hàng đợi rỗng / limit âm', () {
      expect(selectSession(queue(2, 1), _now, limit: 50), hasLength(3));
      expect(selectSession(queue(0, 0), _now, limit: 8), isEmpty);
      expect(selectSession(queue(2, 1), _now, limit: -1), isEmpty);
    });
  });

  group('sessionCount / ước tính thời gian', () {
    test('số phiên làm tròn lên', () {
      expect(sessionCount(0, 20), 0);
      expect(sessionCount(20, 20), 1);
      expect(sessionCount(61, 20), 4);
      expect(sessionCount(120, 30), 4);
      expect(sessionCount(5, 0), 0);
    });

    test('trung vị: lẻ, chẵn, bỏ 0, cắt trần 60 s, mặc định 12 s', () {
      expect(medianCardDurationMs([]), defaultCardDurationMs);
      expect(medianCardDurationMs([0, 0]), defaultCardDurationMs);
      expect(medianCardDurationMs([5000, 9000, 20000]), 9000);
      expect(medianCardDurationMs([4000, 8000]), 6000);
      expect(medianCardDurationMs([1000, 500000, 900000]), 60000);
    });

    test('số phút làm tròn lên, tối thiểu 1 khi có thẻ', () {
      expect(estimateMinutes(0, 12000), 0);
      expect(estimateMinutes(1, 12000), 1);
      expect(estimateMinutes(20, 12000), 4);
      expect(estimateMinutes(21, 12000), 5);
    });
  });

  group('SessionStatsCollector / tổng kết (M6.4)', () {
    test('đếm thẻ, % nhớ (rating >= Khó), combo max', () {
      final s = SessionStatsCollector();
      for (final r in [3, 3, 1, 2, 4, 1, 3, 3]) {
        s.add(r, 1000);
      }
      final sum = s.build();
      expect((sum.reviewed, sum.remembered), (8, 6));
      expect(sum.rememberedPercent, 75);
      expect(sum.maxCombo, 2); // chuỗi: 2, (Quên), 2, (Quên), 2
    });

    test('mỗi thẻ cắt trần 60 s khi cộng thời gian', () {
      final s = SessionStatsCollector()
        ..add(3, 5000)
        ..add(3, 600000)
        ..add(3, -5);
      expect(s.build().durationMs, 65000);
    });

    test('phiên rỗng: % nhớ null, không chia cho 0', () {
      final sum = SessionStatsCollector().build();
      expect((sum.reviewed, sum.rememberedPercent, sum.maxCombo, sum.durationMs), (0, null, 0, 0));
    });

    test('goalProgressText: chưa đạt / vừa đạt / vượt mục tiêu', () {
      expect(goalProgressText(before: 5, after: 12, goal: 30), '5 → 12/30');
      expect(goalProgressText(before: 18, after: 30, goal: 30), '18 → 30/30 ✓');
      expect(goalProgressText(before: 18, after: 41, goal: 30), '18 → 30/30 ✓');
    });

    test('formatDuration', () {
      expect(formatDuration(0), '0 giây');
      expect(formatDuration(45000), '45 giây');
      expect(formatDuration(60000), '1 phút');
      expect(formatDuration(75000), '1 phút 15 giây');
    });
  });

  group('DeviceFeedbackService (M6.2) tôn trọng cài đặt âm/rung', () {
    test('bật cả hai: đúng → ting + rung nhẹ; sai → bup + rung vừa; xong → fanfare + rung mạnh', () {
      final sfx = _FakeSfx();
      final hap = _FakeHaptics();
      final s = DeviceFeedbackService(soundEnabled: () => true, hapticEnabled: () => true, sfx: sfx, haptics: hap)
        ..correct()
        ..wrong()
        ..sessionDone()
        ..comboMilestone(5);
      expect(sfx.played, [Sfx.ting, Sfx.bup, Sfx.fanfare, Sfx.ting]);
      expect(hap.played, [HapticKind.light, HapticKind.medium, HapticKind.heavy, HapticKind.medium]);
      expect(s, isNotNull);
    });

    test('tắt âm: không phát âm nhưng vẫn rung; tắt rung: ngược lại', () {
      var sound = false, haptic = true;
      final sfx = _FakeSfx();
      final hap = _FakeHaptics();
      final s = DeviceFeedbackService(soundEnabled: () => sound, hapticEnabled: () => haptic, sfx: sfx, haptics: hap)
        ..correct();
      expect(sfx.played, isEmpty);
      expect(hap.played, [HapticKind.light]);
      sound = true;
      haptic = false;
      s.wrong();
      expect(sfx.played, [Sfx.bup]);
      expect(hap.played, [HapticKind.light]);
    });

    test('tắt cả hai: im lặng hoàn toàn; đổi cài đặt có hiệu lực ngay (đọc lúc phát)', () {
      var on = false;
      final sfx = _FakeSfx();
      final hap = _FakeHaptics();
      final s = DeviceFeedbackService(soundEnabled: () => on, hapticEnabled: () => on, sfx: sfx, haptics: hap)
        ..sessionDone();
      expect(sfx.played.isEmpty && hap.played.isEmpty, isTrue);
      on = true;
      s.sessionDone();
      expect(sfx.played, [Sfx.fanfare]);
    });
  });

  group('AppSettingsData M6', () {
    test('mặc định: mục tiêu 30, bật âm/rung, 20 thẻ/phiên', () {
      const s = AppSettingsData();
      expect((s.dailyCardGoal, s.soundEnabled, s.hapticEnabled, s.sessionChunkSize), (30, true, true, 20));
    });

    test('snapToChoice: giá trị lạ về mặc định', () {
      expect(snapToChoice(60, dailyCardGoalChoices, 30), 60);
      expect(snapToChoice(7, dailyCardGoalChoices, 30), 30);
      expect(snapToChoice(25, sessionChunkChoices, 20), 20);
    });
  });
}

class _FakeSfx implements SfxPlayer {
  final played = <Sfx>[];

  @override
  Future<void> play(Sfx sfx) async => played.add(sfx);

  @override
  Future<void> dispose() async {}
}

class _FakeHaptics implements Haptics {
  final played = <HapticKind>[];

  @override
  Future<void> vibrate(HapticKind kind) async => played.add(kind);
}
