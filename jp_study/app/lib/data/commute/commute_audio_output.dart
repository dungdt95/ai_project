import 'dart:async';

import 'package:just_audio/just_audio.dart';

/// Phát từng file của playlist. Tách interface để test dùng bản giả (DEV_RULES §2.5).
abstract interface class CommuteAudioOutput {
  /// Phát [path] tới khi hết file hoặc bị [stop]; ném nếu không mở được.
  Future<void> play(String path, {double speed = 1.0});

  Future<void> pause();

  Future<void> resume();

  Future<void> stop();

  Future<void> setSpeed(double speed);

  Future<void> dispose();
}

/// Bản thật: một `AudioPlayer` RIÊNG cho nghe rảnh tay (không dùng chung player audio gói / phòng thi / SFX).
class JustAudioCommuteOutput implements CommuteAudioOutput {
  AudioPlayer? _player;
  Completer<void>? _done;
  StreamSubscription<PlayerState>? _sub;

  AudioPlayer get _p => _player ??= AudioPlayer();

  @override
  Future<void> play(String path, {double speed = 1.0}) async {
    final player = _p;
    _finish();
    final done = _done = Completer<void>();
    await _sub?.cancel();
    _sub = player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed) _finish();
    });
    await player.setFilePath(path);
    await player.setSpeed(speed);
    // `play()` hoàn tất cả khi tạm dừng, nên chờ trạng thái `completed` thay vì chờ future đó.
    player.play().ignore();
    return done.future;
  }

  void _finish() {
    final d = _done;
    _done = null;
    if (d != null && !d.isCompleted) d.complete();
  }

  @override
  Future<void> pause() async => _player?.pause();

  @override
  Future<void> resume() async => _player?.play().ignore();

  @override
  Future<void> stop() async {
    await _player?.stop();
    _finish();
  }

  @override
  Future<void> setSpeed(double speed) async => _player?.setSpeed(speed);

  @override
  Future<void> dispose() async {
    await _sub?.cancel();
    _sub = null;
    _finish();
    final p = _player;
    _player = null;
    await p?.dispose();
  }
}
