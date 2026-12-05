import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:path/path.dart' as p;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../../../core/ai/ai_settings.dart';
import '../../../core/ai/gemini_client.dart';
import '../../../core/database/hive_boxes.dart';
import '../../../core/storage/app_dirs.dart';
import '../../library/data/ai_metadata_service.dart';
import '../../library/domain/song.dart';
import 'audio_downloader.dart';
import 'ytdlp_service.dart';

/// Turns exceptions from `youtube_explode_dart`/`dio`/`dart:io` into a short
/// Vietnamese message fit for display, instead of the raw exception dump.
String friendlyYoutubeErrorMessage(Object error) {
  if (error is AllEnginesFailed) {
    return 'Không tải được.\n'
        '• ${error.primaryName}: ${friendlyYoutubeErrorMessage(error.primaryError)}\n'
        '• ${error.fallbackName}: ${friendlyYoutubeErrorMessage(error.fallbackError)}';
  }
  if (error is RequestLimitExceededException) {
    return 'YouTube đang tạm giới hạn do có quá nhiều yêu cầu từ mạng này. '
        'Vui lòng đợi vài phút rồi thử lại.';
  }
  if (error is VideoUnavailableException) {
    return 'Video không tồn tại, ở chế độ riêng tư, hoặc đã bị gỡ.';
  }
  if (error is VideoUnplayableException) {
    return 'Video này không thể tải (có thể bị giới hạn độ tuổi hoặc chặn khu vực).';
  }
  if (error is YoutubeExplodeException) {
    return 'Không lấy được thông tin từ YouTube. Vui lòng thử lại sau.';
  }
  if (error is SocketException || error is HttpException) {
    return 'Không có kết nối mạng. Vui lòng kiểm tra Internet và thử lại.';
  }
  if (error is TimeoutException) {
    return 'Kết nối tới YouTube quá chậm hoặc bị treo. Vui lòng thử lại.';
  }
  if (error is DioException) {
    if (CancelToken.isCancel(error)) return 'Đã huỷ tải.';
    return 'Lỗi tải xuống: ${error.message ?? error.type.name}';
  }
  if (error is PlatformException) {
    switch (error.code) {
      case 'CANCELLED':
        return 'Đã huỷ tải.';
      // Kèm chi tiết kỹ thuật (rút gọn) để người dùng chụp màn hình gửi lại khi cần
      // chẩn đoán. Không khuyên "mở lại app": lỗi init không tự hết khi mở lại.
      case 'INIT_FAILED':
        return 'Không khởi động được lõi tải yt-dlp; app sẽ tải bằng engine dự phòng. '
            'Chi tiết: ${_brief(error.message)}';
      case 'DOWNLOAD_FAILED':
        return 'Lõi yt-dlp không tải được (hãy thử Cập nhật lõi tải). '
            'Chi tiết: ${_brief(error.message)}';
      case 'COMMAND_FAILED':
        return 'Lệnh yt-dlp thất bại. Vui lòng kiểm tra mạng và thử lại. '
            'Chi tiết: ${_brief(error.message)}';
    }
  }
  return 'Đã có lỗi xảy ra, vui lòng thử lại.';
}

String _brief(String? message) {
  final m = (message ?? 'không rõ').trim().replaceAll(RegExp(r'\s+'), ' ');
  return m.length > 160 ? '${m.substring(0, 160)}…' : m;
}

class YoutubeRepo {
  YoutubeRepo() : _yt = YoutubeExplode() {
    final explode = YoutubeExplodeDownloader(_yt);
    final ytdlp = YtDlpService();
    // yt-dlp là engine chính trên Android; youtube_explode là lưới an toàn.
    _downloader = ytdlp.isSupported
        ? FallbackDownloader(YtDlpDownloader(ytdlp), explode)
        : explode;
  }

  final YoutubeExplode _yt;
  late final AudioDownloader _downloader;
  final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 15),
  ));

  // ── Search ────────────────────────────────────────────────────────────────

  Future<List<Video>> search(String query) async {
    final results = await _yt.search.search(query);
    return results.whereType<Video>().take(20).toList();
  }

  /// Get single video info from URL or ID.
  Future<Video?> getVideo(String urlOrId) async {
    try {
      return await _yt.videos.get(urlOrId);
    } catch (e) {
      debugPrint('getVideo error: $e');
      return null;
    }
  }

  /// Video của playlist (tối đa [limit]). Có timeout vì youtube_explode không tự timeout.
  Future<List<Video>> getPlaylistVideos(String playlistId, {int limit = 200}) =>
      _yt.playlists
          .getVideos(playlistId)
          .take(limit)
          .toList()
          .timeout(const Duration(seconds: 45));

  // ── Download ──────────────────────────────────────────────────────────────

  /// Downloads the best audio stream for [video].
  /// Calls [onProgress] with 0.0–1.0 during download.
  /// Returns the saved [Song] on success, or throws.
  Future<Song> downloadAudio(
    Video video, {
    required void Function(double) onProgress,
    CancelToken? cancelToken,
  }) async {
    final dir = await AppDirs.musicDir();
    final filePath = await _downloader.download(
      video.id.value,
      title: video.title,
      outputDir: dir.path,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );

    // 4. Ảnh bìa (lỗi không được làm hỏng lần tải nhạc), rồi tạo Song và lưu Hive
    final artworkPath = await _downloadArtwork(video);
    var title = video.title;
    var artist = video.author;

    // 5. Nếu người dùng bật tự chuẩn hoá bằng AI trong Cài đặt: gọi nhanh (tối đa 8s).
    final aiSettings = AiSettings.fromMap(HiveBoxes.settings.get('ai_settings'));
    if (aiSettings.autoCleanOnDownload && aiSettings.hasApiKey) {
      try {
        final cleaned = await AiMetadataService(GeminiClient()).cleanSingle(
          settings: aiSettings,
          title: title,
          artist: artist,
          timeout: const Duration(seconds: 8),
        );
        title = cleaned.title;
        artist = cleaned.artist;
      } catch (e) {
        debugPrint('AI tự chuẩn hoá tiêu đề lỗi (giữ tên gốc): $e');
      }
    }

    // Tải lại bài đã có (vd. file bị mất): giữ yêu thích/lượt nghe.
    final old = HiveBoxes.songs.get(video.id.value);
    final song = Song(
      id: video.id.value,
      title: title,
      artist: artist,
      album: 'YouTube',
      filePath: filePath,
      durationMs: video.duration?.inMilliseconds ?? 0,
      artworkPath: artworkPath,
      addedAt: DateTime.now(),
      isFavorite: old?.isFavorite ?? false,
      playCount: old?.playCount ?? 0,
      lastPlayedAt: old?.lastPlayedAt,
    );

    await HiveBoxes.songs.put(song.id, song);
    return song;
  }

  Future<void> cancelDownload(CancelToken token) async {
    token.cancel('Người dùng huỷ');
  }

  /// Tải thumbnail về artworkDir, thử độ phân giải cao → thấp. Mọi lỗi chỉ log, trả null.
  Future<String?> _downloadArtwork(Video video) async {
    final thumbs = video.thumbnails;
    final urls = [thumbs.highResUrl, thumbs.standardResUrl, thumbs.lowResUrl];
    try {
      final dir = await AppDirs.artworkDir();
      final target = p.join(dir.path, '${video.id.value}.jpg');
      for (final url in urls) {
        try {
          await _dio.download(url, target);
          return target;
        } catch (e) {
          debugPrint('Tải ảnh bìa lỗi ($url): $e');
          final f = File(target);
          if (f.existsSync()) await f.delete();
        }
      }
    } catch (e) {
      debugPrint('Ảnh bìa YouTube lỗi: $e');
    }
    return null;
  }

  void dispose() {
    _yt.close();
    _dio.close();
  }
}
