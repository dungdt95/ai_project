import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../../features/library/domain/song.dart';

class MusicAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  final _player = AudioPlayer();
  // Giữ tham chiếu để xoá phần tử mà không phải nạp lại cả hàng đợi.
  ConcatenatingAudioSource? _source;

  MusicAudioHandler() {
    _player.playbackEventStream.listen(_broadcastState);
    _player.currentIndexStream.listen(_onCurrentIndex);
    _configureSession();
  }

  Future<void> _configureSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (e) {
      debugPrint('Không cấu hình được AudioSession: $e');
    }
  }

  // currentIndex của just_audio là chỉ số trong danh sách gốc (kể cả khi shuffle),
  // khớp với thứ tự của `queue`.
  void _onCurrentIndex(int? index) {
    final q = queue.value;
    if (index != null && index >= 0 && index < q.length) {
      mediaItem.add(q[index]);
    }
  }

  // ── Queue management ─────────────────────────────────────────────────────────

  /// Nạp hàng đợi, KHÔNG phát. [initialPosition] dùng cho resume.
  Future<void> setQueueFromSongs(List<Song> songs, int startIndex,
      {Duration initialPosition = Duration.zero}) async {
    final items = songs.map(_songToMediaItem).toList();
    queue.add(items);
    mediaItem.add(items[startIndex]);

    final sources = songs.map((s) => AudioSource.uri(Uri.file(s.filePath))).toList();
    final source = ConcatenatingAudioSource(children: sources);
    _source = source;
    await _player.setAudioSource(source,
        initialIndex: startIndex, initialPosition: initialPosition);
  }

  /// Gỡ bài theo `MediaItem.id` (= đường dẫn file) khỏi player và `queue`.
  Future<void> removeQueueItemWhere(String filePath) async {
    final idx = queue.value.indexWhere((m) => m.id == filePath);
    if (idx >= 0) await removeQueueItemAt(idx);
  }

  /// Gỡ bài ở [index]. Hàng đợi rỗng thì dừng hẳn và xoá mediaItem.
  @override
  Future<void> removeQueueItemAt(int index) async {
    final items = [...queue.value];
    if (index < 0 || index >= items.length) return;
    items.removeAt(index);
    if (items.isEmpty) {
      await _player.stop();
      _source = null;
      queue.add(const []);
      mediaItem.add(null);
      return;
    }
    await _source?.removeAt(index);
    queue.add(items);
    final cur = _player.currentIndex;
    if (cur != null && cur >= 0 && cur < items.length) mediaItem.add(items[cur]);
  }

  // ── Controls ─────────────────────────────────────────────────────────────────

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (_player.hasNext) {
      await _player.seekToNext();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    // If > 3s in — restart; else go to previous
    if ((_player.position.inSeconds) > 3) {
      await _player.seek(Duration.zero);
    } else if (_player.hasPrevious) {
      await _player.seekToPrevious();
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    await _player.seek(Duration.zero, index: index);
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode == AudioServiceShuffleMode.all;
    await _player.setShuffleModeEnabled(enabled);
    playbackState.add(playbackState.value.copyWith(shuffleMode: shuffleMode));
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final loopMode = switch (repeatMode) {
      AudioServiceRepeatMode.one  => LoopMode.one,
      AudioServiceRepeatMode.all  => LoopMode.all,
      _                           => LoopMode.off,
    };
    await _player.setLoopMode(loopMode);
    playbackState.add(playbackState.value.copyWith(repeatMode: repeatMode));
  }

  // ── Streams ───────────────────────────────────────────────────────────────────

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<int?> get currentIndexStream => _player.currentIndexStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  bool get playing => _player.playing;
  Duration get position => _player.position;
  int? get currentIndex => _player.currentIndex;

  void _broadcastState(PlaybackEvent event) {
    final isPlaying = _player.playing;
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        isPlaying ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: switch (_player.processingState) {
        ProcessingState.idle      => AudioProcessingState.idle,
        ProcessingState.loading   => AudioProcessingState.loading,
        ProcessingState.buffering => AudioProcessingState.buffering,
        ProcessingState.ready     => AudioProcessingState.ready,
        ProcessingState.completed => AudioProcessingState.completed,
      },
      playing: isPlaying,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: event.currentIndex,
    ));
  }

  static MediaItem _songToMediaItem(Song s) => MediaItem(
        id: s.filePath,
        title: s.title,
        artist: s.artist,
        album: s.album,
        duration: Duration(milliseconds: s.durationMs),
        artUri: s.artworkPath != null ? Uri.file(s.artworkPath!) : null,
      );
}
