import 'dart:async';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../features/library/domain/playlist.dart';
import '../../features/library/domain/song.dart';
import '../../core/database/hive_boxes.dart';
import 'audio_handler.dart';
import 'playback_speed.dart';
import 'play_count_tracker.dart';
import 'playback_resume.dart';
import 'queue_ops.dart';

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

  /// Đổi đường dẫn file của bài [id] (sau khi chuyển ra thư mục Music); giữ nguyên `id`.
  /// Lưu Hive và phát state mới. Trả bài đã sửa, null nếu không có bài.
  Future<Song?> updateFilePath(String id, String newPath) async {
    final song = state.where((s) => s.id == id).firstOrNull;
    if (song == null) return null;
    song.filePath = newPath;
    if (song.isInBox) await song.save();
    state = [...state];
    return song;
  }

  /// Đảo trạng thái yêu thích của bài [id]; lưu Hive và phát state mới.
  /// Trả trạng thái mới, null nếu không có bài.
  Future<bool?> toggleFavorite(String id) async {
    final song = state.where((s) => s.id == id).firstOrNull;
    if (song == null) return null;
    song.isFavorite = !song.isFavorite;
    state = [...state];
    if (song.isInBox) await song.save();
    return song.isFavorite;
  }

  /// Ghi nhận một lượt nghe của bài [id]: tăng `playCount`, đặt `lastPlayedAt`.
  /// Chỉ gọi một lần mỗi lượt đếm nên ghi Hive ngay không dày.
  void recordPlay(String id, {DateTime? at}) {
    final song = state.where((s) => s.id == id).firstOrNull;
    if (song == null) return;
    song.playCount += 1;
    song.lastPlayedAt = at ?? DateTime.now();
    if (song.isInBox) song.save();
    state = [...state];
  }

  /// Cập nhật độ dài thật cho bài có `durationMs == 0` (file chọn tay không có metadata).
  void updateDuration(String id, int durationMs) {
    final song = state.where((s) => s.id == id).firstOrNull;
    if (song == null || song.durationMs > 0 || durationMs <= 0) return;
    song.durationMs = durationMs;
    if (song.isInBox) song.save();
    state = [...state];
  }

  /// Đổi tên/nghệ sĩ của bài [id]; lưu Hive và phát state mới. Trả bài đã sửa
  /// (null nếu không có bài hoặc title rỗng).
  Song? updateMetadata(String id, {required String title, required String artist}) {
    final song = state.where((s) => s.id == id).firstOrNull;
    final t = title.trim();
    if (song == null || t.isEmpty) return null;
    song.title = t;
    song.artist = artist.trim().isEmpty ? 'Unknown' : artist.trim();
    if (song.isInBox) song.save();
    state = _sorted(state);
    return song;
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

  /// Tạo playlist mới kèm sẵn danh sách bài hát (dùng cho Smart Playlist AI).
  Future<Playlist> createWithSongs(String name, List<String> songIds) async {
    final p = Playlist(
      id: _uuid.v4(),
      name: name,
      songIds: [...songIds],
      createdAt: DateTime.now(),
    );
    await HiveBoxes.playlists.put(p.id, p);
    state = [...state, p];
    return p;
  }

  /// Nạp lại toàn bộ playlist từ Hive (dùng sau khi phục hồi bản sao lưu).
  void reloadFromHive() {
    state = HiveBoxes.playlists.values.toList();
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
    this.speed = 1.0,
  });

  final Song? currentSong;
  final List<Song> queue;
  final int currentIndex;
  final bool isPlaying;
  final Duration duration;
  final bool shuffle;
  final AudioServiceRepeatMode repeatMode;
  final double speed;

  PlayerState copyWith({
    Song? currentSong,
    List<Song>? queue,
    int? currentIndex,
    bool? isPlaying,
    Duration? duration,
    bool? shuffle,
    AudioServiceRepeatMode? repeatMode,
    double? speed,
    bool clearCurrentSong = false,
  }) => PlayerState(
    currentSong: clearCurrentSong ? null : (currentSong ?? this.currentSong),
    queue: queue ?? this.queue,
    currentIndex: currentIndex ?? this.currentIndex,
    isPlaying: isPlaying ?? this.isPlaying,
    duration: duration ?? this.duration,
    shuffle: shuffle ?? this.shuffle,
    repeatMode: repeatMode ?? this.repeatMode,
    speed: speed ?? this.speed,
  );
}

/// Kết quả [PlayerNotifier.playSong] để UI báo người dùng.
class PlayResult {
  const PlayResult({this.skipped = 0, this.selectedMissing = false, this.error});

  /// Số bài bị bỏ qua vì file không còn trên máy.
  final int skipped;

  /// Bài được chọn mất file nên không phát.
  final bool selectedMissing;

  /// Trình phát không nạp được nguồn (câu tiếng Việt), null nếu ổn.
  final String? error;

  bool get ok => !selectedMissing && error == null;
}

/// Kết quả "Phát tiếp theo / Thêm vào hàng đợi" để UI báo người dùng.
enum QueueAddResult { started, added, moved, unchanged, duplicate, missingFile }

Future<bool> _fileExists(String path) => File(path).exists();

class PlayerNotifier extends StateNotifier<PlayerState> {
  PlayerNotifier(
    this._handler, {
    this.onDurationResolved,
    this.onPlayCounted,
    this.loadSnapshot,
    this.saveSnapshot,
    this.loadSpeed,
    this.saveSpeed,
    this.isFavorite,
    this.onToggleFavorite,
    this.fileExists = _fileExists,
  }) : super(const PlayerState()) {
    _tracker = PlayCountTracker(onCounted: (id) => onPlayCounted?.call(id));
    _subs.addAll([
      _handler.playbackState.listen(_onPlaybackState),
      _handler.currentIndexStream.listen(_onIndex),
      _handler.durationStream.listen(_onDuration),
      // Chỉ đưa vào tracker, không đụng state: vị trí đổi nhiều lần/giây.
      _handler.positionStream.listen(_tracker.onPosition),
      _handler.notificationActionStream.listen(_onNotificationAction),
    ]);
    // Lưu vị trí định kỳ khi đang phát; không ghi theo từng tick.
    _saveTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (state.isPlaying) _persist();
    });
  }

  final MusicAudioHandler _handler;

  /// Gọi khi biết độ dài thật của bài đang phát (để lưu lại nếu `durationMs == 0`).
  final void Function(Song song, Duration duration)? onDurationResolved;
  /// Gọi khi một bài được tính 1 lượt nghe (xem [PlayCountTracker]).
  final void Function(String songId)? onPlayCounted;
  final PlaybackSnapshot? Function()? loadSnapshot;
  final void Function(PlaybackSnapshot snapshot)? saveSnapshot;
  final double? Function()? loadSpeed;
  final void Function(double speed)? saveSpeed;
  /// Tra trạng thái yêu thích của bài (từ thư viện) để vẽ nút tim trên thông báo.
  final bool Function(String songId)? isFavorite;
  /// Đảo yêu thích của bài; gọi khi người dùng bấm tim trên thông báo.
  final void Function(String songId)? onToggleFavorite;
  final Future<bool> Function(String path) fileExists;
  final _subs = <StreamSubscription<dynamic>>[];
  late final PlayCountTracker _tracker;
  Timer? _saveTimer;

  // Chặn ghi snapshot trước khi restore xong, kẻo state rỗng lúc khởi động ghi đè snapshot cũ.
  bool _persistEnabled = false;

  bool _relocating = false;

  @override
  void dispose() {
    _saveTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  void _persist({Duration? position}) {
    if (!_persistEnabled || saveSnapshot == null || state.queue.isEmpty) return;
    final idx = state.currentIndex.clamp(0, state.queue.length - 1);
    saveSnapshot!(PlaybackSnapshot(
      queueIds: state.queue.map((s) => s.id).toList(),
      index: idx,
      positionMs: (position ?? _handler.position).inMilliseconds,
      shuffle: state.shuffle,
      repeat: state.repeatMode.name,
    ));
  }

  void _onPlaybackState(PlaybackState s) {
    final wasPlaying = state.isPlaying;
    final shuffle = s.shuffleMode == AudioServiceShuffleMode.all;
    final modeChanged = shuffle != state.shuffle || s.repeatMode != state.repeatMode;
    state = state.copyWith(
      isPlaying: s.playing,
      shuffle: shuffle,
      repeatMode: s.repeatMode,
      speed: s.speed,
    );
    if ((wasPlaying && !s.playing) || modeChanged) _persist();
  }

  // Dùng currentIndex của just_audio (chỉ số trong danh sách gốc, đúng cả khi shuffle)
  // thay vì suy từ mediaItem để không lệch lúc vừa setQueue.
  void _onNotificationAction(String action) {
    if (action != MusicAudioHandler.favoriteAction) return;
    final id = state.currentSong?.id;
    if (id != null) onToggleFavorite?.call(id);
  }

  /// Đẩy trạng thái tim của bài hiện tại sang handler (nút trên thông báo). Gọi khi đổi
  /// bài và khi thư viện đổi (yêu thích bật/tắt từ bất kỳ đâu).
  void syncFavorite() {
    final id = state.currentSong?.id;
    _handler.setFavoriteState(id != null && (isFavorite?.call(id) ?? false));
  }

  void _onIndex(int? idx) {
    // Đang thay nguồn của một bài trong hàng đợi: chỉ số trung gian không đáng tin.
    if (_relocating) return;
    if (idx == null || idx < 0 || idx >= state.queue.length) return;
    final changed = idx != state.currentIndex;
    final song = state.queue[idx];
    state = state.copyWith(currentIndex: idx, currentSong: song);
    _tracker.onSongChanged(song.id, duration: Duration(milliseconds: song.durationMs));
    syncFavorite();
    if (changed) _persist(position: Duration.zero);
  }

  void _onDuration(Duration? dur) {
    if (dur == null) return;
    state = state.copyWith(duration: dur);
    _tracker.onDuration(dur);
    // Lấy bài theo index hiện tại của player (không dùng currentSong) để tránh
    // gán nhầm độ dài khi duration phát ra trước lúc state kịp đổi bài.
    final idx = _handler.currentIndex;
    final song = idx != null && idx >= 0 && idx < state.queue.length ? state.queue[idx] : null;
    if (song != null && song.durationMs == 0 && dur > Duration.zero) {
      onDurationResolved?.call(song, dur);
    }
  }

  /// Phát [queue] từ [index], bỏ các bài mất file. Bài được chọn mất file thì không phát.
  Future<PlayResult> playSong(List<Song> queue, int index) async {
    final r = await filterPlayable(queue, index, fileExists);
    if (r.selectedMissing) return const PlayResult(selectedMissing: true);
    _persistEnabled = true;
    final prevState = state;
    state = state.copyWith(
        queue: r.songs, currentIndex: r.index, currentSong: r.songs[r.index]);
    try {
      await _handler.setQueueFromSongs(r.songs, r.index);
    } catch (e) {
      // Khôi phục state cũ để MiniPlayer không kẹt hiển thị bài lỗi.
      state = prevState;
      // Nạp nguồn lỗi (file hỏng, mất quyền đọc...): báo rõ thay vì im lặng.
      return PlayResult(skipped: r.skipped, error: describePlayerError(e));
    }
    // Không await: Future của just_audio play() chỉ hoàn tất khi pause/stop,
    // await ở đây sẽ treo người gọi (UI không mở được NowPlaying). Lỗi khi phát
    // được handler bắt và đẩy qua errorStream.
    unawaited(_handler.play());
    syncFavorite();
    _persist(position: Duration.zero);
    return PlayResult(skipped: r.skipped);
  }

  /// Khôi phục hàng đợi/vị trí lần phát trước từ snapshot. Không tự phát. Gọi một lần sau
  /// khi thư viện đã nạp.
  Future<void> restore(List<Song> library) async {
    try {
      // Áp lại tốc độ đã lưu trước, kể cả khi chưa có snapshot hàng đợi.
      final savedSpeed = loadSpeed?.call();
      if (savedSpeed != null) await _handler.setSpeed(clampSpeed(savedSpeed));
      final snap = loadSnapshot?.call();
      // Người dùng đã bấm phát trước khi restore xong thì giữ nguyên.
      if (snap == null || state.queue.isNotEmpty) return;
      final byId = {for (final s in library) s.id: s};
      final selectedId = snap.queueIds[snap.index];
      final queue = snap.queueIds.map((id) => byId[id]).whereType<Song>().toList();
      final start = queue.indexWhere((s) => s.id == selectedId);
      // Bài đang nghe đã bị xoá: mở bài đầu hàng đợi từ đầu thay vì nhảy vị trí sai.
      final index = start < 0 ? 0 : start;
      final r = await filterPlayable(queue, queue.isEmpty ? -1 : index, fileExists);
      if (r.selectedMissing) return;
      state = state.copyWith(
          queue: r.songs, currentIndex: r.index, currentSong: r.songs[r.index]);
      await _handler.setQueueFromSongs(r.songs, r.index,
          initialPosition: start < 0 ? Duration.zero : Duration(milliseconds: snap.positionMs));
      await _handler.setShuffleMode(
          snap.shuffle ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none);
      await _handler.setRepeatMode(AudioServiceRepeatMode.values.firstWhere(
          (m) => m.name == snap.repeat,
          orElse: () => AudioServiceRepeatMode.none));
      syncFavorite();
    } catch (e) {
      debugPrint('Không khôi phục được lần phát trước: $e');
    } finally {
      _persistEnabled = true;
    }
  }

  /// Gỡ bài có [filePath] khỏi hàng đợi đang phát (gọi trước khi xoá file).
  Future<void> removeFromQueue(String filePath) async {
    final idx = state.queue.indexWhere((s) => s.filePath == filePath);
    if (idx < 0) return;
    final newQueue = [...state.queue]..removeAt(idx);
    if (newQueue.isEmpty) {
      _tracker.onSongChanged(null);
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

  /// `true` nếu [songId] là bài hiện tại của player (đang phát hoặc tạm dừng).
  bool isCurrentSong(String songId) => state.currentSong?.id == songId;

  /// [song] vừa đổi `filePath` (đã có đường dẫn mới): thay nguồn của nó trong hàng
  /// đợi tại đúng vị trí cũ bằng cách gỡ rồi chèn lại. Không dùng cho bài hiện tại
  /// (người gọi phải chặn trước). Hàng đợi/vị trí phát/resume (khoá theo id) giữ nguyên.
  Future<void> relocateQueueSong(Song song) async {
    final idx = state.queue.indexWhere((s) => s.id == song.id);
    if (idx < 0 || idx == state.currentIndex) return;
    _relocating = true;
    try {
      await _handler.removeQueueItemAt(idx);
      await _handler.insertSongAt(idx, song);
      final queue = [...state.queue]..[idx] = song;
      final cur = (_handler.currentIndex ?? state.currentIndex).clamp(0, queue.length - 1);
      state = state.copyWith(queue: queue, currentIndex: cur, currentSong: queue[cur]);
    } finally {
      _relocating = false;
    }
  }

  /// Bài [song] vừa được sửa thông tin: làm mới hàng đợi/bài hiện tại và
  /// thông báo màn hình khoá.
  void refreshSongInfo(Song song) {
    final idx = state.queue.indexWhere((s) => s.id == song.id);
    if (idx < 0) return;
    final queue = [...state.queue]..[idx] = song;
    state = state.copyWith(
      queue: queue,
      currentSong: state.currentSong?.id == song.id ? song : null,
    );
    _handler.updateSongInfo(song);
  }

  /// Đổi thứ tự hàng đợi: bài [oldIndex] tới chỉ số cuối [newIndex] (đã quy đổi theo
  /// ReorderableListView, xem [reorderTargetIndex]). Bài đang phát giữ nguyên.
  Future<void> moveQueueItem(int oldIndex, int newIndex) async {
    final r = moveItem(state.queue, state.currentIndex, oldIndex, newIndex);
    if (r == null) return;
    // Cập nhật state trước: sự kiện currentIndex từ player sẽ tra theo queue mới.
    state = state.copyWith(queue: r.list, currentIndex: r.currentIndex);
    await _handler.moveQueueItem(oldIndex, newIndex);
    _persist();
  }

  /// "Phát tiếp theo". Khi shuffle bật, bài được đặt ngay sau bài đang phát cả trong
  /// thứ tự xáo trộn (xem AnchoredShuffleOrder), nên thật sự phát kế tiếp.
  Future<QueueAddResult> playNext(Song song) async {
    if (state.queue.isEmpty) return _startWith(song);
    final plan = planPlayNext(
        state.queue.map((s) => s.filePath).toList(), state.currentIndex, song.filePath);
    switch (plan.kind) {
      case QueueOpKind.none:
        return QueueAddResult.unchanged;
      case QueueOpKind.move:
        final r = moveItem(state.queue, state.currentIndex, plan.from, plan.to)!;
        state = state.copyWith(queue: r.list, currentIndex: r.currentIndex);
        await _handler.moveQueueItem(plan.from, plan.to, afterCurrent: true);
        _persist();
        return QueueAddResult.moved;
      case QueueOpKind.insert:
        return _insert(plan.to, song, afterCurrent: true);
      case QueueOpKind.duplicate:
        return QueueAddResult.duplicate;
    }
  }

  /// "Thêm vào hàng đợi": thêm cuối, không cho trùng.
  Future<QueueAddResult> addToQueue(Song song) async {
    if (state.queue.isEmpty) return _startWith(song);
    final plan = planAddToQueue(state.queue.map((s) => s.filePath).toList(), song.filePath);
    if (plan.kind == QueueOpKind.duplicate) return QueueAddResult.duplicate;
    return _insert(plan.to, song);
  }

  Future<QueueAddResult> _startWith(Song song) async {
    final r = await playSong([song], 0);
    // Lỗi nạp nguồn: đẩy qua errorStream để SnackBar toàn cục hiện (menu SongTile
    // chỉ hiểu QueueAddResult).
    if (r.error != null) _handler.reportMessage(r.error!);
    return r.selectedMissing ? QueueAddResult.missingFile : QueueAddResult.started;
  }

  Future<QueueAddResult> _insert(int index, Song song, {bool afterCurrent = false}) async {
    if (!await fileExists(song.filePath)) return QueueAddResult.missingFile;
    // Đã await: hàng đợi có thể đổi trong lúc kiểm tra file; tính lại trước khi chèn.
    if (state.queue.any((s) => s.filePath == song.filePath)) return QueueAddResult.duplicate;
    final at = index.clamp(0, state.queue.length);
    final r = insertItem(state.queue, state.currentIndex, at, song);
    state = state.copyWith(queue: r.list, currentIndex: r.currentIndex);
    await _handler.insertSongAt(at, song, afterCurrent: afterCurrent);
    _persist();
    return QueueAddResult.added;
  }

  Future<void> togglePlay() async =>
      state.isPlaying ? await _handler.pause() : unawaited(_handler.play());

  Future<void> next() => _handler.skipToNext();
  Future<void> previous() => _handler.skipToPrevious();
  Future<void> seek(Duration pos) => _handler.seek(pos);
  Future<void> skipToIndex(int index) => _handler.skipToQueueItem(index);

  /// Đổi tốc độ phát (0.5–2.0) và lưu lại để áp khi mở app lần sau.
  Future<void> setSpeed(double speed) async {
    final s = clampSpeed(speed);
    await _handler.setSpeed(s);
    saveSpeed?.call(s);
  }

  /// Tua tương đối [offset] (âm = lùi), giới hạn trong [0, độ dài bài].
  Future<void> seekBy(Duration offset) {
    var target = _handler.position + offset;
    if (target < Duration.zero) target = Duration.zero;
    final dur = _handler.duration;
    if (dur != null && target > dur) target = dur;
    return _handler.seek(target);
  }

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
  final notifier = PlayerNotifier(
    ref.read(audioHandlerProvider),
    onDurationResolved: (song, dur) => ref
        .read(libraryProvider.notifier)
        .updateDuration(song.id, dur.inMilliseconds),
    onPlayCounted: (id) => ref.read(libraryProvider.notifier).recordPlay(id),
    loadSnapshot: () => PlaybackSnapshot.fromMap(HiveBoxes.settings.get(HiveBoxes.keyPlayback)),
    saveSnapshot: (snap) => HiveBoxes.settings.put(HiveBoxes.keyPlayback, snap.toMap()),
    loadSpeed: () => (HiveBoxes.settings.get(HiveBoxes.keyPlaybackSpeed) as num?)?.toDouble(),
    saveSpeed: (v) => HiveBoxes.settings.put(HiveBoxes.keyPlaybackSpeed, v),
    isFavorite: (id) => ref
        .read(libraryProvider)
        .any((s) => s.id == id && s.isFavorite),
    onToggleFavorite: (id) => ref.read(libraryProvider.notifier).toggleFavorite(id),
  );
  // Yêu thích đổi từ bất kỳ đâu (NowPlaying, menu, thông báo) thì cập nhật tim trên thông báo.
  ref.listen(libraryProvider, (_, __) => notifier.syncFavorite());
  return notifier;
});

/// Vị trí phát tách riêng: đổi nhiều lần/giây nên chỉ widget cần mới watch.
final playerPositionProvider = StreamProvider<Duration>((ref) {
  return ref.watch(audioHandlerProvider).positionStream;
});

/// Lỗi phát nhạc từ handler (ExoPlayer), để màn gốc hiện SnackBar.
final playerErrorProvider = StreamProvider<String>((ref) {
  return ref.watch(audioHandlerProvider).errorStream;
});
