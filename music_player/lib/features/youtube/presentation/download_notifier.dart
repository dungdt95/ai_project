import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../../../core/audio/player_provider.dart';
import '../data/youtube_repo.dart' show YoutubeRepo, friendlyYoutubeErrorMessage;
import '../domain/download_queue.dart';
import '../domain/download_task.dart';

// Map videoId → DownloadTask
class DownloadNotifier extends StateNotifier<Map<String, DownloadTask>> {
  DownloadNotifier(this._ref) : super({});

  final Ref _ref;
  final _repo = YoutubeRepo();
  final _cancelTokens = <String, CancelToken>{};

  // Hàng đợi tải playlist: tối đa một bài của hàng đợi chạy tại một thời điểm.
  final _queue = DownloadQueue();
  final _queuedVideos = <String, Video>{};
  bool _queueRunning = false;

  bool _inLibrary(String id) => _ref.read(libraryProvider).any((s) => s.id == id);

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
    final skip = <String>{
      for (final v in videos)
        if (_inLibrary(v.id.value) || (state[v.id.value]?.isActive ?? false)) v.id.value,
    };
    final added = _queue.enqueue(videos.map((v) => v.id.value), skip: skip);
    if (added.isEmpty) return 0;
    final byId = {for (final v in videos) v.id.value: v};
    final next = {...state};
    for (final id in added) {
      final v = byId[id]!;
      _queuedVideos[id] = v;
      next[id] = DownloadTask(
        videoId: id,
        title: v.title,
        author: v.author,
        thumbnailUrl: v.thumbnails.highResUrl,
        durationSeconds: v.duration?.inSeconds,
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
        final video = _queuedVideos.remove(id);
        if (video == null) continue;
        // _run tự bắt lỗi từng bài nên một bài hỏng không dừng cả hàng.
        await _run(video);
      }
    } finally {
      _queueRunning = false;
    }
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
