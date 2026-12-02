import 'package:just_audio/just_audio.dart';

import 'audio_player_service.dart';

/// Trình phát cho phòng thi (nghe hiểu): nạp 1 file, phát/tạm dừng, tua, đổi tốc độ, theo dõi vị trí.
/// Tách interface để test dùng bản giả (DEV_RULES §2.5). Interface riêng (không mở rộng
/// [AudioPlayerService]) để các bản giả của M2/M3 không bị ảnh hưởng.
abstract interface class ExamAudioPlayer {
  /// Nạp file; ném [AudioPlayException] nếu không mở được.
  Future<void> load(String absolutePath);

  /// Bắt đầu phát (không chờ phát xong).
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);

  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;
  Stream<bool> get playingStream;

  /// Phát `true` khi phát hết file.
  Stream<bool> get completedStream;

  Future<void> dispose();
}

/// Bản thật dùng `just_audio`; tạo player lười ở lần nạp đầu.
class JustAudioExamPlayer implements ExamAudioPlayer {
  AudioPlayer? _p;

  AudioPlayer get _player => _p ??= AudioPlayer();

  @override
  Future<void> load(String absolutePath) async {
    try {
      await _player.stop();
      await _player.setFilePath(absolutePath);
    } on Object {
      throw const AudioPlayException('Không phát được âm thanh. Hãy thử lại hoặc cài lại gói nội dung.');
    }
  }

  @override
  Future<void> play() async {
    _player.play().ignore();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async => _p?.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<bool> get playingStream => _player.playingStream;

  @override
  Stream<bool> get completedStream =>
      _player.processingStateStream.map((s) => s == ProcessingState.completed).distinct();

  @override
  Future<void> dispose() async {
    final p = _p;
    _p = null;
    await p?.dispose();
  }
}
