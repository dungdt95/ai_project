import 'dart:async';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../../features/library/domain/song.dart';
import 'playback_speed.dart';
import 'queue_ops.dart';

class MusicAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  final _player = AudioPlayer();
  // Giữ tham chiếu để xoá phần tử mà không phải nạp lại cả hàng đợi.
  ConcatenatingAudioSource? _source;
  var _shuffleOrder = AnchoredShuffleOrder();
  final _errors = StreamController<String>.broadcast();

  /// Lỗi phát nhạc dạng câu tiếng Việt để UI hiện SnackBar.
  Stream<String> get errorStream => _errors.stream;

  // Handler không biết Hive/Riverpod: nút Yêu thích trên thông báo chỉ phát sự kiện ra
  // đây, PlayerNotifier xử lý rồi đẩy trạng thái tim ngược lại bằng [setFavoriteState].
  final _notificationActions = StreamController<String>.broadcast();
  bool _favorite = false;

  static const favoriteAction = 'toggleFavorite';
  static const shuffleAction = 'toggleShuffle';

  /// Sự kiện từ nút tuỳ biến trên thông báo cần app xử lý (hiện chỉ [favoriteAction]).
  Stream<String> get notificationActionStream => _notificationActions.stream;

  /// Cập nhật tim trên thông báo theo bài đang phát; vẽ lại nút khi đổi.
  void setFavoriteState(bool favorite) {
    if (_favorite == favorite) return;
    _favorite = favorite;
    _publishControls();
  }

  void reportError(Object e) {
    debugPrint('Lỗi phát nhạc: $e');
    _errors.add(describePlayerError(e));
  }

  /// Đẩy một câu thông báo đã soạn sẵn.
  void reportMessage(String message) => _errors.add(message);

  MusicAudioHandler() {
    // Lỗi ExoPlayer (file hỏng, không có quyền đọc, codec...) đến qua onError của
    // playbackEventStream; không nghe thì lỗi bị nuốt và trình phát im lặng.
    _player.playbackEventStream.listen(_broadcastState,
        onError: (Object e, StackTrace _) => reportError(e));
    _player.currentIndexStream.listen(_onCurrentIndex);
    _configureSession();
  }

  Future<void> _configureSession() async {
    // AudioSession chỉ hỗ trợ cấu hình trên Android/iOS; bỏ qua trên Desktop.
    if (!Platform.isAndroid && !Platform.isIOS) return;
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

    final sources =
        songs.map((s) => AudioSource.uri(Uri.file(s.filePath))).toList();
    // Mỗi nguồn cần ShuffleOrder riêng (nó giữ danh sách chỉ số theo nguồn).
    _shuffleOrder = AnchoredShuffleOrder();
    final source = ConcatenatingAudioSource(
        children: sources, shuffleOrder: _shuffleOrder);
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
    if (cur != null && cur >= 0 && cur < items.length) {
      mediaItem.add(items[cur]);
    }
  }

  /// Chuyển bài [oldIndex] tới chỉ số cuối [newIndex] (đã trừ 1 theo quy ước
  /// ReorderableListView). [afterCurrent]: khi shuffle, đặt bài ngay sau bài đang phát
  /// trong thứ tự xáo trộn (dùng cho "Phát tiếp theo").
  Future<void> moveQueueItem(int oldIndex, int newIndex,
      {bool afterCurrent = false}) async {
    final cur = _player.currentIndex ?? 0;
    final r = moveItem(queue.value, cur, oldIndex, newIndex);
    if (r == null) return;
    // Cập nhật queue trước để sự kiện currentIndex phát ra trong lúc move tra đúng bài.
    queue.add(r.list);
    // Phần đồng bộ của move (cập nhật shuffleOrder) chạy ngay khi gọi nên đặt/xoá cờ quanh lời gọi.
    _shuffleOrder.anchor = afterCurrent ? r.currentIndex : null;
    final f = _source?.move(oldIndex, newIndex);
    _shuffleOrder.anchor = null;
    await f;
    _refreshMediaItem();
  }

  /// Chèn [song] tại [index]. [afterCurrent] như ở [moveQueueItem].
  Future<void> insertSongAt(int index, Song song,
      {bool afterCurrent = false}) async {
    final items = queue.value;
    if (index < 0 || index > items.length || _source == null) return;
    final cur = _player.currentIndex ?? 0;
    final r = insertItem(items, cur, index, _songToMediaItem(song));
    queue.add(r.list);
    // Phần đồng bộ của insert (cập nhật shuffleOrder) chạy ngay khi gọi, nên đặt cờ trước
    // và xoá ngay sau lời gọi, không cần giữ qua await.
    _shuffleOrder.anchor = afterCurrent ? r.currentIndex : null;
    final f = _source!.insert(index, AudioSource.uri(Uri.file(song.filePath)));
    _shuffleOrder.anchor = null;
    await f;
    _refreshMediaItem();
  }

  /// Cập nhật tiêu đề/nghệ sĩ của bài có cùng đường dẫn trong `queue`; nếu là bài
  /// đang phát thì `mediaItem` đổi theo (thông báo/màn hình khoá).
  void updateSongInfo(Song song) {
    final items = [...queue.value];
    final idx = items.indexWhere((m) => m.id == song.filePath);
    if (idx < 0) return;
    items[idx] = items[idx].copyWith(title: song.title, artist: song.artist);
    queue.add(items);
    _refreshMediaItem();
  }

  void _refreshMediaItem() {
    final cur = _player.currentIndex;
    final q = queue.value;
    if (cur != null && cur >= 0 && cur < q.length) mediaItem.add(q[cur]);
  }

  // ── Controls ─────────────────────────────────────────────────────────────────

  @override
  Future<void> play() async {
    // Người gọi không await (Future chỉ xong khi pause/stop) nên phải tự bắt lỗi ở đây.
    try {
      await _player.play();
    } catch (e) {
      reportError(e);
    }
  }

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
    playbackState.add(playbackState.value.copyWith(
      shuffleMode: shuffleMode,
      controls: _controls(),
    ));
  }

  @override
  Future<void> setSpeed(double speed) async {
    final s = clampSpeed(speed);
    await _player.setSpeed(s);
    playbackState.add(playbackState.value.copyWith(speed: s));
  }

  @override
  Future<dynamic> customAction(String name,
      [Map<String, dynamic>? extras]) async {
    switch (name) {
      case favoriteAction:
        _notificationActions.add(favoriteAction);
      case shuffleAction:
        await setShuffleMode(_player.shuffleModeEnabled
            ? AudioServiceShuffleMode.none
            : AudioServiceShuffleMode.all);
    }
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final loopMode = switch (repeatMode) {
      AudioServiceRepeatMode.one => LoopMode.one,
      AudioServiceRepeatMode.all => LoopMode.all,
      _ => LoopMode.off,
    };
    await _player.setLoopMode(loopMode);
    playbackState.add(playbackState.value.copyWith(repeatMode: repeatMode));
  }

  // ── Streams ───────────────────────────────────────────────────────────────────

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<int?> get currentIndexStream => _player.currentIndexStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  double get volume => _player.volume;
  Stream<double> get volumeStream => _player.volumeStream;
  Future<void> setVolume(double volume) =>
      _player.setVolume(volume.clamp(0.0, 1.0));
  bool get playing => _player.playing;
  Duration get position => _player.position;
  int? get currentIndex => _player.currentIndex;
  Duration? get duration => _player.duration;
  Stream<void> get completedStream => _player.processingStateStream
      .where((s) => s == ProcessingState.completed);

  static final _favoriteControl = MediaControl.custom(
      androidIcon: 'drawable/ic_favorite',
      label: 'Bỏ yêu thích',
      name: favoriteAction);
  static final _notFavoriteControl = MediaControl.custom(
      androidIcon: 'drawable/ic_favorite_border',
      label: 'Yêu thích',
      name: favoriteAction);
  static final _shuffleOnControl = MediaControl.custom(
      androidIcon: 'drawable/ic_shuffle_on',
      label: 'Tắt xáo trộn',
      name: shuffleAction);
  static final _shuffleOffControl = MediaControl.custom(
      androidIcon: 'drawable/ic_shuffle',
      label: 'Xáo trộn',
      name: shuffleAction);

  // Yêu thích | Trước | Phát/Tạm dừng | Sau | Xáo trộn; chế độ thu gọn giữ 3 nút giữa.
  List<MediaControl> _controls() => [
        _favorite ? _favoriteControl : _notFavoriteControl,
        MediaControl.skipToPrevious,
        _player.playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        _player.shuffleModeEnabled ? _shuffleOnControl : _shuffleOffControl,
      ];

  void _publishControls() =>
      playbackState.add(playbackState.value.copyWith(controls: _controls()));

  void _broadcastState(PlaybackEvent event) {
    final isPlaying = _player.playing;
    playbackState.add(playbackState.value.copyWith(
      controls: _controls(),
      // Tua ±10s (khoảng cách đặt ở AudioServiceConfig) cho tai nghe/màn hình khoá;
      // thông báo chỉ đủ chỗ cho 5 nút.
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
        MediaAction.fastForward,
        MediaAction.rewind,
      },
      androidCompactActionIndices: const [1, 2, 3],
      processingState: switch (_player.processingState) {
        ProcessingState.idle => AudioProcessingState.idle,
        ProcessingState.loading => AudioProcessingState.loading,
        ProcessingState.buffering => AudioProcessingState.buffering,
        ProcessingState.ready => AudioProcessingState.ready,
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

/// Thứ tự xáo trộn của just_audio chèn phần tử mới ở vị trí ngẫu nhiên. Khi [anchor]
/// được đặt (chỉ số, theo đánh số sau thao tác, của bài đang phát), phần tử mới được
/// đặt ngay sau bài đó trong thứ tự phát để "Phát tiếp theo" đúng cả khi shuffle.
class AnchoredShuffleOrder extends DefaultShuffleOrder {
  int? anchor;

  @override
  void insert(int index, int count) {
    final a = anchor;
    if (a == null) return super.insert(index, count);
    for (var i = 0; i < indices.length; i++) {
      if (indices[i] >= index) indices[i] += count;
    }
    final pos = indices.indexOf(a) + 1;
    indices.insertAll(pos, List.generate(count, (i) => index + i));
  }
}

/// Đổi lỗi của just_audio/ExoPlayer sang câu tiếng Việt ngắn (kèm mã để chẩn đoán).
String describePlayerError(Object e) {
  if (e is PlayerException) {
    final detail = e.message ?? '';
    return 'Không phát được bài hát (mã ${e.code}${detail.isEmpty ? '' : ': $detail'}). '
        'File có thể bị hỏng, đã bị xoá hoặc app không còn quyền đọc.';
  }
  if (e is PlayerInterruptedException) {
    return 'Việc nạp bài hát bị gián đoạn, vui lòng thử lại.';
  }
  return 'Không phát được bài hát: $e';
}
