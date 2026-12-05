import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../../../core/audio/player_provider.dart';
import '../../../core/database/hive_boxes.dart';
import '../data/youtube_repo.dart' show YoutubeRepo, friendlyYoutubeErrorMessage;
import '../domain/download_queue.dart';
import '../domain/download_task.dart';
import '../domain/pending_download.dart';

/// Các bài còn dở từ lần mở app trước, đang chờ người dùng chọn "Tải tiếp"/"Bỏ".
final savedDownloadsProvider = StateProvider<List<PendingDownload>>((_) => const []);

// Map videoId → DownloadTask
class DownloadNotifier extends StateNotifier<Map<String, DownloadTask>> {
  DownloadNotifier(this._ref) : super({});

  final Ref _ref;
  final _repo = YoutubeRepo();
  final _cancelTokens = <String, CancelToken>{};

  // Hàng đợi tải playlist: tối đa một bài của hàng đợi chạy tại một thời điểm.
  final _queue = DownloadQueue();
  // Chỉ có khi bài được xếp hàng trong phiên này; bài khôi phục từ Hive thì lấy
  // Video bằng `getVideo(id)` ngay trước khi tải.
  final _queuedVideos = <String, Video>{};
  bool _queueRunning = false;

  // Bài còn dở từ lần trước chưa được quyết định; vẫn được giữ trong Hive.
  List<PendingDownload> _unresolved = const [];
  // Chặn ghi trước khi đọc xong hàng đợi đã lưu, kẻo ghi đè bằng danh sách rỗng.
  bool _persistEnabled = false;
  String _lastSavedKey = '';

  bool _inLibrary(String id) => _ref.read(libraryProvider).any((s) => s.id == id);

  // Hàng đợi được lưu lại mỗi khi tập bài đang chờ/đang tải thay đổi.
  @override
  set state(Map<String, DownloadTask> value) {
    super.state = value;
    _persist();
  }

  void _persist() {
    if (!_persistEnabled) return;
    final active = [
      for (final t in state.values)
        if (t.isActive)
          PendingDownload(
            videoId: t.videoId,
            title: t.title,
            author: t.author,
            thumbnailUrl: t.thumbnailUrl,
            durationSeconds: t.durationSeconds,
          ),
    ];
    final merged = mergePending(active, _unresolved);
    final key = merged.map((e) => e.videoId).join(',');
    if (key == _lastSavedKey) return;
    _lastSavedKey = key;
    try {
      HiveBoxes.settings.put(HiveBoxes.keyDownloadQueue, encodePendingDownloads(merged));
    } catch (e) {
      debugPrint('Không lưu được hàng đợi tải: $e');
    }
  }

  /// Đọc hàng đợi đã lưu (gọi một lần sau frame đầu). Không tự tải: bài chưa có trong
  /// thư viện được đưa vào [savedDownloadsProvider] để UI hỏi người dùng.
  void restoreSaved() {
    try {
      final saved = decodePendingDownloads(HiveBoxes.settings.get(HiveBoxes.keyDownloadQueue));
      _unresolved = [for (final p in saved) if (!_inLibrary(p.videoId)) p];
      _ref.read(savedDownloadsProvider.notifier).state = _unresolved;
    } catch (e) {
      debugPrint('Không đọc được hàng đợi tải đã lưu: $e');
    } finally {
      _persistEnabled = true;
      _persist();
    }
  }

  /// "Tải tiếp": đưa các bài còn dở vào hàng đợi tải tuần tự.
  int resumeSaved() {
    final items = _unresolved;
    _unresolved = const [];
    _ref.read(savedDownloadsProvider.notifier).state = const [];
    final n = _enqueuePending(items);
    _persist();
    return n;
  }

  /// "Bỏ": quên các bài còn dở.
  void discardSaved() {
    _unresolved = const [];
    _ref.read(savedDownloadsProvider.notifier).state = const [];
    _persist();
  }

  /// Tải ngay (bấm tay), không qua hàng đợi.
  Future<void> startDownload(Video video) async {
    final id = video.id.value;
    if (state.containsKey(id) && state[id]!.isActive) return;
    // Bài đã có trong thư viện (kể cả từ lần mở app trước) thì không tải lại.
    if (_inLibrary(id)) return;
    await _run(video);
  }

  /// Đưa cả danh sách vào hàng đợi tải tuần tự; trả số bài thật sự được xếp hàng
  /// (bỏ qua bài đã có trong thư viện hoặc đang tải/đang chờ).
  int enqueueAll(List<Video> videos) {
    return _enqueuePending([
      for (final v in videos)
        PendingDownload(
          videoId: v.id.value,
          title: v.title,
          author: v.author,
          thumbnailUrl: v.thumbnails.highResUrl,
          durationSeconds: v.duration?.inSeconds,
        ),
    ], videos: {for (final v in videos) v.id.value: v});
  }

  /// [videos]: Video đã có sẵn theo id, để khỏi gọi mạng lấy lại lúc tải.
  int _enqueuePending(List<PendingDownload> items, {Map<String, Video> videos = const {}}) {
    final skip = <String>{
      for (final i in items)
        if (_inLibrary(i.videoId) || (state[i.videoId]?.isActive ?? false)) i.videoId,
    };
    final added = _queue.enqueue(items.map((i) => i.videoId), skip: skip);
    if (added.isEmpty) return 0;
    final byId = {for (final i in items) i.videoId: i};
    final next = {...state};
    for (final id in added) {
      final i = byId[id]!;
      final v = videos[id];
      if (v != null) _queuedVideos[id] = v;
      next[id] = DownloadTask(
        videoId: id,
        title: i.title,
        author: i.author,
        thumbnailUrl: i.thumbnailUrl,
        durationSeconds: i.durationSeconds,
        status: DownloadStatus.queued,
      );
    }
    state = next;
    unawaited(_pump());
    return added.length;
  }

  Future<void> _pump() async {
    if (_queueRunning) return;
    _queueRunning = true;
    try {
      while (mounted) {
        final r = _queue.takeNext(_inLibrary);
        for (final id in r.skipped) {
          _queuedVideos.remove(id);
          _removeTask(id);
        }
        final id = r.next;
        if (id == null) break;
        final video = _queuedVideos.remove(id) ?? await _resolveVideo(id);
        if (!mounted) return;
        if (video == null) {
          final t = state[id];
          if (t != null) {
            state = {
              ...state,
              id: t.copyWith(
                  status: DownloadStatus.error,
                  errorMsg: 'Không lấy được thông tin video, vui lòng thử lại.'),
            };
          }
          continue;
        }
        // _run tự bắt lỗi từng bài nên một bài hỏng không dừng cả hàng.
        await _run(video);
      }
    } finally {
      _queueRunning = false;
    }
  }

  /// Lấy Video của bài khôi phục từ lần trước; null nếu lỗi mạng/video không còn.
  Future<Video?> _resolveVideo(String id) {
    final t = state[id];
    if (t != null) {
      // Đang lấy thông tin nghĩa là đã bắt đầu xử lý: hiện như đang tải.
      state = {...state, id: t.copyWith(status: DownloadStatus.downloading)};
    }
    return _repo.getVideo(id).timeout(const Duration(seconds: 30), onTimeout: () => null);
  }

  Future<void> _run(Video video) async {
    final id = video.id.value;
    final task = DownloadTask(
      videoId: id,
      title: video.title,
      author: video.author,
      thumbnailUrl: video.thumbnails.highResUrl,
      durationSeconds: video.duration?.inSeconds,
      status: DownloadStatus.downloading,
    );

    state = {...state, id: task};
    final cancelToken = CancelToken();
    _cancelTokens[id] = cancelToken;

    try {
      final song = await _repo.downloadAudio(
        video,
        cancelToken: cancelToken,
        onProgress: (p) {
          final current = state[id];
          if (mounted && current != null) {
            state = {...state, id: current.copyWith(progress: p)};
          }
        },
      );
      if (!mounted) return;

      // Add to library
      _ref.read(libraryProvider.notifier).addSongs([song]);

      state = {
        ...state,
        id: task.copyWith(
          status: DownloadStatus.done,
          progress: 1.0,
          filePath: song.filePath,
        ),
      };
    } catch (e) {
      if (!mounted) return;
      state = {
        ...state,
        id: task.copyWith(status: DownloadStatus.error, errorMsg: friendlyYoutubeErrorMessage(e)),
      };
    } finally {
      _cancelTokens.remove(id);
    }
  }

  /// Huỷ bài đang tải, hoặc bỏ bài đang chờ khỏi hàng đợi.
  void cancel(String videoId) {
    if (_queue.remove(videoId)) {
      _queuedVideos.remove(videoId);
      _removeTask(videoId);
      return;
    }
    _cancelTokens[videoId]?.cancel();
  }

  void _removeTask(String videoId) {
    final map = Map<String, DownloadTask>.from(state);
    map.remove(videoId);
    state = map;
  }

  void remove(String videoId) => _removeTask(videoId);

  @override
  void dispose() {
    _queue.clear();
    _queuedVideos.clear();
    for (final t in _cancelTokens.values) {
      t.cancel();
    }
    _repo.dispose();
    super.dispose();
  }
}

final downloadProvider =
    StateNotifierProvider<DownloadNotifier, Map<String, DownloadTask>>(
  (ref) => DownloadNotifier(ref),
);
