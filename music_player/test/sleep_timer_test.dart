import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/audio/sleep_timer.dart';

void main() {
  test('remaining tính theo clock inject, không âm', () {
    final t0 = DateTime(2026, 1, 1, 12);
    final s = SleepTimerState(
        mode: SleepTimerMode.timed, endsAt: t0.add(const Duration(minutes: 15)));
    expect(s.remaining(t0.add(const Duration(minutes: 5))), const Duration(minutes: 10));
    expect(s.remaining(t0.add(const Duration(hours: 1))), Duration.zero);
    expect(const SleepTimerState().remaining(t0), Duration.zero);
  });

  group('TrackEndDetector', () {
    const dur = Duration(minutes: 3);
    test('báo khi vị trí nhảy về đầu sau khi sát cuối bài', () {
      final d = TrackEndDetector();
      expect(d.onPosition(const Duration(seconds: 100), dur), isFalse);
      expect(d.onPosition(const Duration(seconds: 179), dur), isFalse);
      expect(d.onPosition(const Duration(milliseconds: 100), dur), isTrue);
    });
    test('tua lùi giữa bài không bị tính là hết bài', () {
      final d = TrackEndDetector();
      d.onPosition(const Duration(seconds: 100), dur);
      expect(d.onPosition(const Duration(seconds: 5), dur), isFalse);
    });
  });

  group('SleepTimerNotifier', () {
    SleepTimerNotifier make(void Function() onExpire, DateTime Function() now,
            {Stream<Duration>? pos, Stream<void>? done}) =>
        SleepTimerNotifier(
          onExpire: onExpire,
          positions: pos ?? const Stream.empty(),
          duration: () => const Duration(minutes: 3),
          completed: done ?? const Stream.empty(),
          now: now,
        );

    // Dùng thời lượng thật rất ngắn thay vì fake_async (không phải dependency của project).
    test('hết giờ thì gọi pause một lần và về off', () async {
      var fired = 0;
      final now = DateTime(2026);
      final n = make(() => fired++, () => now);
      n.startTimed(const Duration(milliseconds: 40));
      expect(n.state.mode, SleepTimerMode.timed);
      expect(n.state.endsAt, DateTime(2026).add(const Duration(milliseconds: 40)));
      expect(fired, 0);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(fired, 1);
      expect(n.state.mode, SleepTimerMode.off);
      n.dispose();
    });

    test('huỷ thì không còn bắn', () async {
      var fired = 0;
      final n = make(() => fired++, DateTime.now);
      n.startTimed(const Duration(milliseconds: 40));
      n.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(fired, 0);
      n.dispose();
    });

    test('hết bài hiện tại: bắn khi vị trí quay về đầu (LoopMode.one)', () async {
      final pos = StreamController<Duration>();
      var fired = 0;
      final n = make(() => fired++, DateTime.now, pos: pos.stream);
      n.startEndOfTrack();
      pos.add(const Duration(seconds: 120));
      pos.add(const Duration(seconds: 179));
      await Future<void>.delayed(Duration.zero);
      expect(fired, 0);
      pos.add(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(fired, 1);
      expect(n.state.mode, SleepTimerMode.off);
      n.dispose();
      await pos.close();
    });

    test('hết bài hiện tại: bắn khi completed', () async {
      final done = StreamController<void>();
      var fired = 0;
      final n = make(() => fired++, DateTime.now, done: done.stream);
      n.startEndOfTrack();
      done.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(fired, 1);
      n.dispose();
      await done.close();
    });
  });
}
