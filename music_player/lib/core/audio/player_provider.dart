import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../features/library/domain/playlist.dart';
import '../../features/library/domain/song.dart';
import '../../core/database/hive_boxes.dart';
import 'audio_handler.dart';

final audioHandlerProvider = Provider<MusicAudioHandler>((ref) {
  throw UnimplementedError('Must be overridden in main');
});

// ── Library ───────────────────────────────────────────────────────────────────

enum SortMode { title, artist, recentlyAdded }

class LibraryNotifier extends StateNotifier<List<Song>> {
  /// [initial] là dữ liệu nạp sẵn (provider truyền từ Hive); tách ra để test không cần Hive.
  LibraryNotifier({List<Song> initial = const []}) : super([]) {
    state = _sorted(initial);
  }

  SortMode _sort = SortMode.title;
  SortMode get sortMode => _sort;

  void setSongs(List<Song> songs) => state = _sorted(songs);

  /// Upsert theo `id`: bài đã có thì được thay bằng bản mới, không tạo bản trùng.
  void addSongs(List<Song> songs) {
    final byId = {for (final s in state) s.id: s};
    for (final s in songs) {
      byId[s.id] = s;
    }
    state = _sorted(byId.values.toList());
  }

  void removeSong(String id) => state = state.where((s) => s.id != id).toList();

  /// Cập nhật độ dài thật cho bài có `durationMs == 0` (file chọn tay không có metadata).
  void updateDuration(String id, int durationMs) {
    final song = state.where((s) => s.id == id).firstOrNull;
    if (song == null || song.durationMs > 0 || durationMs <= 0) return;
    song.durationMs = durationMs;
    if (song.isInBox) song.save();
    state = [...state];
  }

  void setSort(SortMode mode) {
    _sort = mode;
    state = _sorted(state);
  }

  List<Song> _sorted(List<Song> songs) {
    final list = [...songs];
    switch (_sort) {
      case SortMode.title:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case SortMode.artist:
        list.sort((a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
      case SortMode.recentlyAdded:
        list.sort((a, b) => b.addedAt.compareTo(a.addedAt));
    }
    return list;
  }
}

final libraryProvider = StateNotifierProvider<LibraryNotifier, List<Song>>(
  (_) => LibraryNotifier(initial: HiveBoxes.songs.values.toList()),
);

// ── Playlists ─────────────────────────────────────────────────────────────────

/// Danh sách id sau khi gỡ mọi lần xuất hiện của [songId].
List<String> withoutSongId(List<String> songIds, String songId) =>
    songIds.where((id) => id != songId).toList();

class PlaylistNotifier extends StateNotifier<List<Playlist>> {
  PlaylistNotifier() : super(HiveBoxes.playlists.values.toList());

  final _uuid = const Uuid();

  Future<Playlist> create(String name) async {
    final p = Playlist(
      id: _uuid.v4(),
      name: name,
      songIds: [],
      createdAt: DateTime.now(),
    );
    await HiveBoxes.playlists.put(p.id, p);
    state = [...state, p];
    return p;
  }

  Future<void> addSong(String playlistId, String songId) async {
    final p = HiveBoxes.playlists.get(playlistId);
    if (p == null || p.songIds.contains(songId)) return;
    p.songIds = [...p.songIds, songId];
    await p.save();
    state = [...state];
  }

  Future<void> removeSong(String playlistId, String songId) async {
    final p = HiveBoxes.playlists.get(playlistId);
    if (p == null) return;
    p.songIds = withoutSongId(p.songIds, songId);
    await p.save();
    state = [...state];
  }

  /// Gỡ [songId] khỏi mọi playlist (Hive + state) khi bài bị xoá khỏi thư viện.
  Future<void> removeSongEverywhere(String songId) async {
    for (final p in HiveBoxes.playlists.values.toList()) {
      if (!p.songIds.contains(songId)) continue;
      p.songIds = withoutSongId(p.songIds, songId);
      await p.save();
    }
    state = [...state];
  }

  Future<void> delete(String playlistId) async {
    await HiveBoxes.playlists.delete(playlistId);
    state = state.where((p) => p.id != playlistId).toList();
  }

  Future<void> rename(String playlistId, String newName) async {
    final p = HiveBoxes.playlists.get(playlistId);
    if (p == null) return;
    p.name = newName;
    await p.save();
    state = [...state];
  }

  List<Song> getSongs(String playlistId, List<Song> allSongs) {
    final p = HiveBoxes.playlists.get(playlistId);
    if (p == null) return [];
    final map = {for (final s in allSongs) s.id: s};
    return p.songIds.map((id) => map[id]).whereType<Song>().toList();
  }
}

final playlistProvider = StateNotifierProvider<PlaylistNotifier, List<Playlist>>(
  (_) => PlaylistNotifier(),
);

// ── Player ────────────────────────────────────────────────────────────────────

class PlayerState {
  const PlayerState({
    this.currentSong,
    this.queue = const [],
    this.currentIndex = 0,
    this.isPlaying = false,
    this.duration = Duration.zero,
    this.shuffle = false,
    this.repeatMode = AudioServiceRepeatMode.none,
  });

  final Song? currentSong;
  final List<Song> queue;
  final int currentIndex;
  final bool isPlaying;
  final Duration duration;
  final bool shuffle;
  final AudioServiceRepeatMode repeatMode;

  PlayerState copyWith({
    Song? currentSong,
    List<Song>? queue,
    int? currentIndex,
    bool? isPlaying,
    Duration? duration,
    bool? shuffle,
    AudioServiceRepeatMode? repeatMode,
    bool clearCurrentSong = false,
  }) => PlayerState(
    currentSong: clearCurrentSong ? null : (currentSong ?? this.currentSong),
    queue: queue ?? this.queue,
    currentIndex: currentIndex ?? this.currentIndex,
    isPlaying: isPlaying ?? this.isPlaying,
    duration: duration ?? this.duration,
    shuffle: shuffle ?? this.shuffle,
    repeatMode: repeatMode ?? this.repeatMode,
  );
}

class PlayerNotifier extends StateNotifier<PlayerState> {
  PlayerNotifier(this._handler, {this.onDurationResolved}) : super(const PlayerState()) {
    _subs.addAll([
      _handler.playbackState.listen(_onPlaybackState),
      _handler.currentIndexStream.listen(_onIndex),
      _handler.durationStream.listen(_onDuration),
    ]);
  }

  final MusicAudioHandler _handler;

  /// Gọi khi biết độ dài thật của bài đang phát (để lưu lại nếu `durationMs == 0`).
  final void Function(Song song, Duration duration)? onDurationResolved;
  final _subs = <StreamSubscription<dynamic>>[];

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  void _onPlaybackState(PlaybackState s) {
    state = state.copyWith(
      isPlaying: s.playing,
      shuffle: s.shuffleMode == AudioServiceShuffleMode.all,
      repeatMode: s.repeatMode,
    );
  }

  // Dùng currentIndex của just_audio (chỉ số trong danh sách gốc, đúng cả khi shuffle)
  // thay vì suy từ mediaItem để không lệch lúc vừa setQueue.
  void _onIndex(int? idx) {
    if (idx == null || idx < 0 || idx >= state.queue.length) return;
    state = state.copyWith(currentIndex: idx, currentSong: state.queue[idx]);
  }

  void _onDuration(Duration? dur) {
    if (dur == null) return;
    state = state.copyWith(duration: dur);
    // Lấy bài theo index hiện tại của player (không dùng currentSong) để tránh
    // gán nhầm độ dài khi duration phát ra trước lúc state kịp đổi bài.
    final idx = _handler.currentIndex;
    final song = idx != null && idx >= 0 && idx < state.queue.length ? state.queue[idx] : null;
    if (song != null && song.durationMs == 0 && dur > Duration.zero) {
      onDurationResolved?.call(song, dur);
    }
  }

  Future<void> playSong(List<Song> queue, int index) async {
    state = state.copyWith(queue: queue, currentIndex: index, currentSong: queue[index]);
    await _handler.setQueueFromSongs(queue, index);
    await _handler.play();
  }

  /// Gỡ bài có [filePath] khỏi hàng đợi đang phát (gọi trước khi xoá file).
  Future<void> removeFromQueue(String filePath) async {
    final idx = state.queue.indexWhere((s) => s.filePath == filePath);
    if (idx < 0) return;
    final newQueue = [...state.queue]..removeAt(idx);
    if (newQueue.isEmpty) {
      await _handler.removeQueueItemAt(idx);
      state = state.copyWith(
          queue: const [],
          currentIndex: 0,
          clearCurrentSong: true,
          duration: Duration.zero);
      return;
    }
    final wasCurrent = idx == state.currentIndex;
    // Cập nhật queue trước để _onIndex (player phát lại chỉ số) tra đúng bài.
    state = state.copyWith(queue: newQueue);
    await _handler.removeQueueItemAt(idx);
    final cur = (_handler.currentIndex ?? 0).clamp(0, newQueue.length - 1);
    state = state.copyWith(
      currentIndex: cur,
      currentSong: newQueue[cur],
      // Bài đang phát bị xoá: player tự sang bài kế, duration cập nhật theo stream.
      duration: wasCurrent ? Duration.zero : state.duration,
    );
  }

  Future<void> togglePlay() async =>
      state.isPlaying ? await _handler.pause() : await _handler.play();

  Future<void> next() => _handler.skipToNext();
  Future<void> previous() => _handler.skipToPrevious();
  Future<void> seek(Duration pos) => _handler.seek(pos);
  Future<void> skipToIndex(int index) => _handler.skipToQueueItem(index);

  Future<void> toggleShuffle() =>
      _handler.setShuffleMode(state.shuffle
          ? AudioServiceShuffleMode.none
          : AudioServiceShuffleMode.all);

  Future<void> cycleRepeat() {
    final next = switch (state.repeatMode) {
      AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
      AudioServiceRepeatMode.all  => AudioServiceRepeatMode.one,
      _                           => AudioServiceRepeatMode.none,
    };
    return _handler.setRepeatMode(next);
  }
}

final playerProvider = StateNotifierProvider<PlayerNotifier, PlayerState>((ref) {
  return PlayerNotifier(
    ref.read(audioHandlerProvider),
    onDurationResolved: (song, dur) => ref
        .read(libraryProvider.notifier)
        .updateDuration(song.id, dur.inMilliseconds),
  );
});

/// Vị trí phát tách riêng: đổi nhiều lần/giây nên chỉ widget cần mới watch.
final playerPositionProvider = StreamProvider<Duration>((ref) {
  return ref.watch(audioHandlerProvider).positionStream;
});
