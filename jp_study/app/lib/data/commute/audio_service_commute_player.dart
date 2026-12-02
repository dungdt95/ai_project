import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart' show MethodChannel;

import '../../core/clock.dart';
import 'commute_audio_output.dart';
import 'commute_engine.dart';
import 'commute_models.dart';
import 'commute_player.dart';
import 'tts_service.dart';

/// Cầu nối giữa [CommuteEngine] và thông báo media của hệ điều hành (Play/Pause/Next/Stop, màn khoá).
class CommuteAudioHandler extends BaseAudioHandler {
  CommuteAudioHandler(this.engine) {
    _sub = engine.states.listen(_onState);
  }

  final CommuteEngine engine;
  StreamSubscription<CommuteState>? _sub;

  void _onState(CommuteState s) {
    final entry = s.entry;
    if (entry != null) {
      // Không có giọng vi-VN: không đọc nghĩa, nên đưa nghĩa lên tiêu đề để vẫn đọc được trên thông báo.
      final title = s.ttsUnavailable && entry.meaning.isNotEmpty ? '${entry.title} — ${entry.meaning}' : entry.title;
      mediaItem.add(MediaItem(id: entry.uid, title: title, album: 'Nghe rảnh tay', artist: entry.meaning));
    }
    playbackState.add(
      PlaybackState(
        controls: s.isActive
            ? [if (s.isPlaying) MediaControl.pause else MediaControl.play, MediaControl.skipToNext, MediaControl.stop]
            : const [],
        systemActions: const {MediaAction.play, MediaAction.pause, MediaAction.skipToNext, MediaAction.stop},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: s.isActive ? AudioProcessingState.ready : AudioProcessingState.idle,
        playing: s.isPlaying,
      ),
    );
  }

  @override
  Future<void> play() => engine.resume();

  @override
  Future<void> pause() => engine.pause();

  @override
  Future<void> skipToNext() => engine.next();

  @override
  Future<void> stop() async {
    await engine.stop();
    await super.stop();
  }

  @override
  Future<void> onTaskRemoved() => stop();

  Future<void> dispose() async => _sub?.cancel();
}

const _permissions = MethodChannel('jpstudy/permissions');

/// Android 13+: xin quyền POST_NOTIFICATIONS (kênh native trong `MainActivity.kt`) để thấy thông báo điều khiển.
/// Không chặn phát: bị từ chối/không có kênh (test, nền tảng khác) thì vẫn nghe được, chỉ thiếu thông báo.
Future<void> requestNotificationPermission() async {
  try {
    await _permissions.invokeMethod<bool>('requestNotifications');
  } on Object {
    // Bỏ qua.
  }
}

/// Bản thật của [CommutePlayer]: engine + dịch vụ nền `audio_service` (khởi tạo lười ở lần phát đầu để không
/// ảnh hưởng khởi động app, SFX, phòng thi hay audio gói).
class AudioServiceCommutePlayer implements CommutePlayer {
  AudioServiceCommutePlayer({required Clock clock, CommuteAudioOutput? output, TtsService? tts})
    : engine = CommuteEngine(output: output ?? JustAudioCommuteOutput(), tts: tts ?? FlutterTtsService(), clock: clock);

  final CommuteEngine engine;
  Future<CommuteAudioHandler?>? _handler;

  /// Khởi tạo dịch vụ nền một lần. Lỗi (vd thiết bị không hỗ trợ) → vẫn phát được nhưng không có thông báo.
  Future<CommuteAudioHandler?> _ensureHandler() => _handler ??= () async {
    await requestNotificationPermission();
    try {
      return await AudioService.init<CommuteAudioHandler>(
        builder: () => CommuteAudioHandler(engine),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.personal.jpstudy.commute',
          androidNotificationChannelName: 'Nghe rảnh tay',
          androidNotificationOngoing: true,
        ),
      );
    } on Object {
      return null;
    }
  }();

  @override
  CommuteState get state => engine.state;

  @override
  Stream<CommuteState> get states => engine.states;

  @override
  Duration? get sleepRemaining => engine.sleepRemaining;

  @override
  Future<void> start(CommutePlaylist playlist) async {
    await _ensureHandler();
    await engine.start(playlist);
  }

  @override
  Future<void> pause() => engine.pause();

  @override
  Future<void> resume() => engine.resume();

  @override
  Future<void> next() => engine.next();

  @override
  Future<void> stop() => engine.stop();

  @override
  void setSpeed(double speed) => engine.setSpeed(speed);

  @override
  void setGap(Duration gap) => engine.setGap(gap);

  @override
  void setSleepTimer(int? minutes) => engine.setSleepTimer(minutes);

  @override
  Future<void> dispose() => engine.dispose();
}
