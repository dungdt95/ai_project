import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'player_provider.dart';
import 'sleep_timer.dart';

final sleepTimerProvider =
    StateNotifierProvider<SleepTimerNotifier, SleepTimerState>((ref) {
  final handler = ref.read(audioHandlerProvider);
  return SleepTimerNotifier(
    onExpire: handler.pause,
    positions: handler.positionStream,
    duration: () => handler.duration,
    completed: handler.completedStream,
  );
});

/// Thời gian còn lại, phát mỗi giây. Tách riêng để chỉ widget đếm ngược rebuild.
final sleepRemainingProvider = StreamProvider.autoDispose<Duration>((ref) async* {
  final s = ref.watch(sleepTimerProvider);
  if (s.mode != SleepTimerMode.timed) {
    yield Duration.zero;
    return;
  }
  while (true) {
    final r = s.remaining(DateTime.now());
    yield r;
    if (r == Duration.zero) return;
    await Future<void>.delayed(const Duration(seconds: 1));
  }
});
