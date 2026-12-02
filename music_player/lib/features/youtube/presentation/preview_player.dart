import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' show AudioPlayer, ProcessingState;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../../../core/audio/player_provider.dart';
import '../data/youtube_repo.dart' show friendlyYoutubeErrorMessage;
import '../data/youtube_stream_source.dart';

class PreviewState {
  const PreviewState({this.videoId, this.loading = false});

  /// Video đang nghe thử (hoặc đang tải luồng khi [loading]); null = không nghe thử.
  final String? videoId;
  final bool loading;
}

/// Nghe thử trực tuyến bằng AudioPlayer riêng: không qua audio_service, không ghi
/// thư viện/resume/hàng đợi. Một bài tại một thời điểm, tự dừng sau [maxDuration].
class PreviewPlayerNotifier extends StateNotifier<PreviewState> {
  PreviewPlayerNotifier(this._pauseMain) : super(const PreviewState());

  static const maxDuration = Duration(seconds: 60);

  final void Function() _pauseMain;
  YoutubeExplode? _yt;
  AudioPlayer? _player;
  StreamSubscription<dynamic>? _stateSub;
  Timer? _limitTimer;
  int _gen = 0;

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    _player = player;
    _stateSub = player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed) stop();
    });
    return player;
  }

  /// Bấm lần nữa vào bài đang nghe thử thì dừng. Trả thông báo lỗi tiếng Việt nếu có.
  Future<String?> toggle(Video video) async {
    final id = video.id.value;
    if (state.videoId == id) {
      stop();
      return null;
    }
    stop();
    final gen = ++_gen;
    state = PreviewState(videoId: id, loading: true);
    _pauseMain();
    try {
      final yt = _yt ??= YoutubeExplode();
      final manifest = await yt.videos.streamsClient
          .getManifest(id)
          .timeout(const Duration(seconds: 20));
      final info = pickPreviewStream(manifest.audioOnly);
      if (info == null) throw StateError('Không có luồng âm thanh');
      if (gen != _gen) return null;

      final player = _ensurePlayer();
      await player
          .setAudioSource(YoutubeStreamAudioSource(yt, info))
          .timeout(const Duration(seconds: 25));
      if (gen != _gen) return null;

      // Không await play(): Future chỉ hoàn tất khi pause/stop.
      unawaited(player.play());
      state = PreviewState(videoId: id);
      _limitTimer = Timer(maxDuration, stop);
      return null;
    } catch (e) {
      debugPrint('Nghe thử lỗi: $e');
      if (gen != _gen) return null;
      stop();
      return 'Không nghe thử được: ${friendlyYoutubeErrorMessage(e)}';
    }
  }

  void stop() {
    _gen++;
    _limitTimer?.cancel();
    _limitTimer = null;
    final player = _player;
    if (player != null && (player.playing || state.videoId != null)) {
      unawaited(player.stop());
    }
    if (mounted && state.videoId != null) state = const PreviewState();
  }

  @override
  void dispose() {
    _limitTimer?.cancel();
    _stateSub?.cancel();
    _player?.dispose();
    _yt?.close();
    super.dispose();
  }
}

final previewPlayerProvider =
    StateNotifierProvider<PreviewPlayerNotifier, PreviewState>((ref) {
  final notifier = PreviewPlayerNotifier(
      () => unawaited(ref.read(audioHandlerProvider).pause()));
  // Phát nhạc chính → dừng nghe thử.
  ref.listen<bool>(playerProvider.select((s) => s.isPlaying), (_, playing) {
    if (playing) notifier.stop();
  });
  return notifier;
});
