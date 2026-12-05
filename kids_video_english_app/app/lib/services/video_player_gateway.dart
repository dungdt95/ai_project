import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import '../domain/models/video_topic.dart';

/// Ảnh chụp trạng thái trình phát tại một thời điểm.
@immutable
class VideoSnapshot {
  const VideoSnapshot({
    this.isInitialized = false,
    this.hasError = false,
    this.isPlaying = false,
    this.isCompleted = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.aspectRatio = 16 / 9,
  });

  final bool isInitialized;
  final bool hasError;
  final bool isPlaying;
  final bool isCompleted;
  final Duration position;
  final Duration duration;
  final double aspectRatio;
}

/// Bọc `video_player` để UI không đụng plugin/File và test thay bằng fake (Q18).
abstract class VideoPlayerGateway {
  ValueListenable<VideoSnapshot> get state;

  Duration get position => state.value.position;
  Duration get duration => state.value.duration;
  bool get isPlaying => state.value.isPlaying;
  bool get isCompleted => state.value.isCompleted;

  /// Ném lỗi nếu không mở được video (thiếu file, định dạng hỏng...).
  Future<void> initialize();
  Future<void> play();
  Future<void> pause();
  Future<void> seekTo(Duration position);

  /// Widget hiển thị khung hình video (chỉ hợp lệ sau [initialize]).
  Widget buildView();

  Future<void> dispose();
}

typedef VideoPlayerGatewayFactory = VideoPlayerGateway Function(
  MediaSource source,
);

/// Cài đặt thật dựa trên [VideoPlayerController].
class PluginVideoPlayerGateway extends VideoPlayerGateway {
  PluginVideoPlayerGateway(this.source)
    : _controller = switch (source) {
        AssetMedia(:final assetPath) => VideoPlayerController.asset(assetPath),
        FileMedia(:final filePath) => VideoPlayerController.file(
          File(filePath),
        ),
      };

  final MediaSource source;
  final VideoPlayerController _controller;
  final ValueNotifier<VideoSnapshot> _state = ValueNotifier(
    const VideoSnapshot(),
  );
  bool _disposed = false;

  @override
  ValueListenable<VideoSnapshot> get state => _state;

  @override
  Future<void> initialize() async {
    final src = source;
    if (src is FileMedia && !await File(src.filePath).exists()) {
      throw FileSystemException('Không tìm thấy video', src.filePath);
    }
    _controller.addListener(_sync);
    await _controller.initialize();
    _sync();
  }

  void _sync() {
    if (_disposed) return;
    final v = _controller.value;
    _state.value = VideoSnapshot(
      isInitialized: v.isInitialized,
      hasError: v.hasError,
      isPlaying: v.isPlaying,
      isCompleted: v.isCompleted,
      position: v.position,
      duration: v.duration,
      aspectRatio: v.isInitialized && v.aspectRatio > 0
          ? v.aspectRatio
          : 16 / 9,
    );
  }

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> seekTo(Duration position) => _controller.seekTo(position);

  @override
  Widget buildView() => VideoPlayer(_controller);

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _controller.removeListener(_sync);
    await _controller.dispose();
    _state.dispose();
  }
}
