import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Dịch vụ phát lại file ghi âm cuộc họp đồng bộ với mốc thời gian transcript.
class AudioPlayerService {
  AudioPlayerService({AudioPlayer? player})
      : _player = player ?? AudioPlayer();

  final AudioPlayer _player;
  String? _loadedPath;
  bool _disposed = false;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<bool> get playingStream => _player.playingStream;
  Stream<double> get speedStream => _player.speedStream;
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;

  Duration get currentPosition => _player.position;
  Duration? get currentDuration => _player.duration;
  bool get isPlaying => _player.playing;
  double get currentSpeed => _player.speed;

  Future<Duration?> loadFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException(
        'Không tìm thấy file ghi âm trên thiết bị.',
        filePath,
      );
    }
    if (_loadedPath == filePath && _player.duration != null) {
      return _player.duration;
    }
    _loadedPath = filePath;
    return _player.setFilePath(filePath);
  }

  Future<void> play() => _player.play();

  Future<void> pause() => _player.pause();

  Future<void> togglePlayPause() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero);
      }
      await _player.play();
    }
  }

  Future<void> seek(Duration position) async {
    final total = _player.duration;
    var clamped = position;
    if (clamped < Duration.zero) clamped = Duration.zero;
    if (total != null && clamped > total) clamped = total;
    await _player.seek(clamped);
  }

  Future<void> seekRelative(Duration offset) async {
    await seek(_player.position + offset);
  }

  Future<void> setSpeed(double speed) async {
    await _player.setSpeed(speed);
  }

  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (e) {
      debugPrint('Lỗi dừng AudioPlayer: $e');
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _player.dispose();
  }
}
