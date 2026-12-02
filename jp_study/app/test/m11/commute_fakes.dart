import 'dart:async';

import 'package:jpstudy/data/commute/commute_audio_output.dart';
import 'package:jpstudy/data/commute/commute_models.dart';
import 'package:jpstudy/data/commute/commute_player.dart';
import 'package:jpstudy/data/commute/tts_service.dart';

/// Bản giả của [CommuteAudioOutput]: ghi sự kiện; `play` chờ [finishCurrent] trừ khi [autoComplete].
class FakeCommuteOutput implements CommuteAudioOutput {
  FakeCommuteOutput({this.autoComplete = true});

  final events = <String>[];
  bool autoComplete;
  Set<String> failPaths = {};
  Completer<void>? _pending;

  @override
  Future<void> play(String path, {double speed = 1.0}) {
    events.add('play:$path@$speed');
    if (failPaths.contains(path)) throw StateError('không mở được $path');
    if (autoComplete) return Future<void>.value();
    return (_pending = Completer<void>()).future;
  }

  void finishCurrent() {
    final p = _pending;
    _pending = null;
    if (p != null && !p.isCompleted) p.complete();
  }

  @override
  Future<void> pause() async => events.add('pause');

  @override
  Future<void> resume() async => events.add('resume');

  @override
  Future<void> stop() async {
    events.add('stop');
    finishCurrent();
  }

  @override
  Future<void> setSpeed(double speed) async => events.add('speed:$speed');

  @override
  Future<void> dispose() async {}
}

class FakeTts implements TtsService {
  FakeTts({this.vietnamese = true});

  bool vietnamese;
  final spoken = <String>[];

  @override
  Future<bool> isVietnameseAvailable() async => vietnamese;

  @override
  Future<bool> isLanguageAvailable(String lang) async => lang == 'vi-VN' ? vietnamese : false;

  @override
  Future<void> speak(String text, {double speed = 1.0, String lang = 'vi-VN'}) async => spoken.add(text);

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

/// Bản giả của [CommutePlayer] cho test màn hình: không phát gì, chỉ ghi lại lời gọi.
class FakeCommutePlayer implements CommutePlayer {
  final calls = <String>[];
  final _c = StreamController<CommuteState>.broadcast();
  CommuteState _s = CommuteState.idle;
  int? sleepMinutes;
  double speed = 1.0;
  Duration gap = defaultCommuteGap;
  CommutePlaylist? started;

  void emit(CommuteState s) {
    _s = s;
    _c.add(s);
  }

  @override
  CommuteState get state => _s;

  @override
  Stream<CommuteState> get states => _c.stream;

  @override
  Duration? get sleepRemaining => sleepMinutes == null ? null : Duration(minutes: sleepMinutes!);

  @override
  Future<void> start(CommutePlaylist playlist) async {
    calls.add('start:${playlist.length}');
    started = playlist;
    emit(
      CommuteState(
        phase: CommutePhase.playing,
        total: playlist.length,
        entry: playlist.entries.first,
        ttsUnavailable: ttsUnavailable,
      ),
    );
  }

  bool ttsUnavailable = false;

  @override
  Future<void> pause() async {
    calls.add('pause');
    emit(_s.copyWith(phase: CommutePhase.paused));
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
    emit(_s.copyWith(phase: CommutePhase.playing));
  }

  @override
  Future<void> next() async => calls.add('next');

  @override
  Future<void> stop() async {
    calls.add('stop');
    emit(const CommuteState());
  }

  @override
  void setSpeed(double v) => speed = v;

  @override
  void setGap(Duration v) => gap = v;

  @override
  void setSleepTimer(int? minutes) => sleepMinutes = minutes;

  @override
  Future<void> dispose() async {
    await _c.close();
  }
}
