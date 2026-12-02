import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum SleepTimerMode { off, timed, endOfTrack }

class SleepTimerState {
  const SleepTimerState({this.mode = SleepTimerMode.off, this.endsAt});
  final SleepTimerMode mode;

  /// Chỉ có khi [mode] là timed.
  final DateTime? endsAt;

  Duration remaining(DateTime now) {
    final end = endsAt;
    if (end == null) return Duration.zero;
    final d = end.difference(now);
    return d.isNegative ? Duration.zero : d;
  }
}

/// Phát hiện bài vừa kết thúc từ dòng vị trí: đang ở sát cuối bài rồi vị trí nhảy
/// về đầu. Bắt được cả chuyển bài tự động lẫn LoopMode.one/all (bài lặp lại không đổi
/// index nên không dựa vào currentIndex được).
class TrackEndDetector {
  static const nearEnd = Duration(seconds: 2);
  static const _minJump = Duration(seconds: 1);

  bool _wasNearEnd = false;
  Duration _last = Duration.zero;

  bool onPosition(Duration pos, Duration? duration) {
    final wrapped = _wasNearEnd && pos < _last - _minJump;
    _wasNearEnd = duration != null && duration > Duration.zero && pos >= duration - nearEnd;
    _last = pos;
    return wrapped;
  }

  void reset() {
    _wasNearEnd = false;
    _last = Duration.zero;
  }
}

/// Hẹn giờ ngủ. Sống trong provider nên đóng màn hình không mất hẹn giờ.
/// Hết giờ chỉ `pause` (không stop) để người dùng bấm phát lại được.
class SleepTimerNotifier extends StateNotifier<SleepTimerState> {
  SleepTimerNotifier({
    required this.onExpire,
    required this.positions,
    required this.duration,
    required this.completed,
    DateTime Function()? now,
  })  : _now = now ?? DateTime.now,
        super(const SleepTimerState());

  final void Function() onExpire;
  final Stream<Duration> positions;
  final Duration? Function() duration;

  /// Phát khi player chạm trạng thái completed (hết bài cuối, không lặp).
  final Stream<void> completed;
  final DateTime Function() _now;

  Timer? _timer;
  final _subs = <StreamSubscription<dynamic>>[];

  void startTimed(Duration d) {
    _disarm();
    state = SleepTimerState(mode: SleepTimerMode.timed, endsAt: _now().add(d));
    _timer = Timer(d, _expire);
  }

  /// Dừng khi bài hiện tại kết thúc; bài kế tiếp (nếu có) đã nạp ở đầu bài, giữ nguyên ở đó.
  void startEndOfTrack() {
    _disarm();
    state = const SleepTimerState(mode: SleepTimerMode.endOfTrack);
    final detector = TrackEndDetector();
    _subs.addAll([
      positions.listen((p) {
        if (detector.onPosition(p, duration())) _expire();
      }),
      completed.listen((_) => _expire()),
    ]);
  }

  void cancel() {
    _disarm();
    state = const SleepTimerState();
  }

  void _expire() {
    _disarm();
    state = const SleepTimerState();
    onExpire();
  }

  void _disarm() {
    _timer?.cancel();
    _timer = null;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  @override
  void dispose() {
    _disarm();
    super.dispose();
  }
}
