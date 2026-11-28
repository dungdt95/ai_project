import 'dart:async';

import '../../core/clock.dart';
import 'commute_audio_output.dart';
import 'commute_models.dart';
import 'commute_player.dart';
import 'sleep_timer.dart';
import 'tts_service.dart';

enum _StepEnd { done, skip, restart }

/// Máy chạy playlist: tuần tự từng bước (audio / nghỉ / TTS), hỗ trợ tạm dừng, bỏ qua, hẹn giờ tắt.
/// Chỉ phụ thuộc [CommuteAudioOutput], [TtsService], [Clock] nên test được bằng bản giả. KHÔNG ghi DB.
class CommuteEngine implements CommutePlayer {
  CommuteEngine({required this.output, required this.tts, required this.clock}) : _sleep = SleepTimer(clock);

  final CommuteAudioOutput output;
  final TtsService tts;
  final Clock clock;
  final SleepTimer _sleep;

  final _controller = StreamController<CommuteState>.broadcast();
  CommuteState _state = CommuteState.idle;
  CommutePlaylist _list = CommutePlaylist.empty;
  int _run = 0, _index = 0, _stepIdx = 0;
  double _speed = 1.0;
  Duration _gap = defaultCommuteGap;
  bool _paused = false, _ttsOk = false, _disposed = false;
  Completer<void>? _resumeWaiter;
  Completer<_StepEnd>? _interrupt;
  CommuteStep? _current;
  Timer? _sleepPoll;

  @override
  CommuteState get state => _state;

  @override
  Stream<CommuteState> get states => _controller.stream;

  @override
  Duration? get sleepRemaining => _sleep.remaining;

  void _emit(CommuteState s) {
    _state = s;
    if (!_disposed && !_controller.isClosed) _controller.add(s);
  }

  @override
  void setSpeed(double speed) {
    _speed = clampCommuteSpeed(speed);
    if (_current is AudioStep) output.setSpeed(_speed).ignore();
  }

  @override
  void setGap(Duration gap) => _gap = clampCommuteGap(gap);

  @override
  void setSleepTimer(int? minutes) {
    if (minutes == null) {
      _sleep.cancel();
    } else {
      _sleep.start(minutes);
    }
  }

  /// Dừng nếu đã đến giờ hẹn. Gọi ở mỗi ranh giới bước và định kỳ khi đang chạy (kể cả lúc tạm dừng).
  Future<void> checkSleepTimer() async {
    if (_state.isActive && _sleep.isExpired) await stop();
  }

  @override
  Future<void> start(CommutePlaylist playlist) async {
    if (_state.isActive) await stop();
    if (playlist.isEmpty) return;
    final run = ++_run;
    _list = playlist;
    _index = 0;
    _stepIdx = 0;
    _paused = false;
    _ttsOk = await _vietnameseOk();
    if (run != _run) return;
    _emit(
      CommuteState(
        phase: CommutePhase.playing,
        total: playlist.length,
        entry: playlist.entries.first,
        ttsUnavailable: !_ttsOk,
      ),
    );
    _sleepPoll?.cancel();
    _sleepPoll = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(checkSleepTimer()));
    unawaited(_loop(run));
  }

  Future<bool> _vietnameseOk() async {
    try {
      return await tts.isVietnameseAvailable();
    } on Object {
      return false;
    }
  }

  Future<void> _loop(int run) async {
    while (run == _run && _index < _list.length) {
      final entry = _list.entries[_index];
      while (_stepIdx < entry.steps.length) {
        await checkSleepTimer();
        if (run != _run) return;
        if (_paused) {
          final w = _resumeWaiter ??= Completer<void>();
          await w.future;
          if (run != _run) return;
          if (_stepIdx >= entry.steps.length) break; // [next] bấm lúc đang tạm dừng
        }
        final end = await _exec(entry.steps[_stepIdx]);
        if (run != _run) return;
        if (end == _StepEnd.skip) break;
        if (end == _StepEnd.done) _stepIdx++;
      }
      _index++;
      _stepIdx = 0;
      if (_index < _list.length) {
        _emit(_state.copyWith(index: _index, entry: _list.entries[_index]));
      }
    }
    if (run == _run) await _finish(finished: true);
  }

  /// Chạy một bước; kết thúc khi xong, bị bỏ qua ([next]) hoặc cần chạy lại (tạm dừng giữa bước nghỉ/TTS).
  Future<_StepEnd> _exec(CommuteStep step) async {
    final interrupt = _interrupt = Completer<_StepEnd>();
    _current = step;
    try {
      final work = switch (step) {
        AudioStep(:final path) => output.play(path, speed: _speed),
        GapStep() => Future<void>.delayed(_gap),
        SpeakStep(:final text) => _ttsOk ? tts.speak(text, speed: _speed) : Future<void>.value(),
      };
      final end = await Future.any<_StepEnd>([work.then((_) => _StepEnd.done), interrupt.future]);
      if (end != _StepEnd.done) await _silence();
      return end;
    } on Object {
      return _StepEnd.done; // file hỏng / TTS lỗi: bỏ bước này, đi tiếp, không crash
    } finally {
      _current = null;
      if (identical(_interrupt, interrupt)) _interrupt = null;
    }
  }

  Future<void> _silence() async {
    try {
      await output.stop();
      await tts.stop();
    } on Object {
      // Dừng thất bại không được làm sập luồng.
    }
  }

  @override
  Future<void> pause() async {
    if (!_state.isPlaying) return;
    _paused = true;
    _emit(_state.copyWith(phase: CommutePhase.paused));
    final cur = _current;
    if (cur is AudioStep) {
      await output.pause();
    } else if (cur != null) {
      final i = _interrupt;
      if (i != null && !i.isCompleted) i.complete(_StepEnd.restart);
    }
  }

  @override
  Future<void> resume() async {
    if (_state.phase != CommutePhase.paused) return;
    _paused = false;
    _emit(_state.copyWith(phase: CommutePhase.playing));
    if (_current is AudioStep) await output.resume();
    final w = _resumeWaiter;
    _resumeWaiter = null;
    if (w != null && !w.isCompleted) w.complete();
  }

  @override
  Future<void> next() async {
    if (!_state.isActive) return;
    if (_paused) {
      _paused = false;
      _emit(_state.copyWith(phase: CommutePhase.playing));
    }
    final i = _interrupt;
    if (i != null && !i.isCompleted) {
      i.complete(_StepEnd.skip);
    } else {
      _stepIdx = _list.entries[_index].steps.length; // đang chờ ở ranh giới: nhảy sang mục kế
    }
    final w = _resumeWaiter;
    _resumeWaiter = null;
    if (w != null && !w.isCompleted) w.complete();
  }

  @override
  Future<void> stop() => _finish(finished: false);

  Future<void> _finish({required bool finished}) async {
    _run++; // vô hiệu hoá vòng lặp đang chạy
    _sleepPoll?.cancel();
    _sleepPoll = null;
    _paused = false;
    _sleep.cancel();
    final w = _resumeWaiter;
    _resumeWaiter = null;
    if (w != null && !w.isCompleted) w.complete();
    final i = _interrupt;
    if (i != null && !i.isCompleted) i.complete(_StepEnd.skip);
    await _silence();
    _emit(CommuteState(ttsUnavailable: _state.ttsUnavailable, finished: finished, total: _list.length));
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    await _finish(finished: false);
    _disposed = true;
    await _controller.close();
    await output.dispose();
    await tts.dispose();
  }
}
