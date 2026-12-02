import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'ytdlp_service.dart';

/// Một engine tải audio YouTube. Trả về đường dẫn file audio đã lưu trong [outputDir].
/// Huỷ qua [cancelToken] phải ném lỗi huỷ của dio (`CancelToken.isCancel(e)`).
abstract class AudioDownloader {
  String get name;

  Future<String> download(
    String videoId, {
    required String title,
    required String outputDir,
    required void Function(double) onProgress,
    CancelToken? cancelToken,
  });
}

DioException _cancelled(CancelToken? token) =>
    token?.cancelError ??
    DioException.requestCancelled(
      requestOptions: RequestOptions(),
      reason: 'Đã huỷ',
    );

/// Engine `youtube_explode_dart` (tải thẳng luồng audio, không cần FFmpeg).
class YoutubeExplodeDownloader implements AudioDownloader {
  YoutubeExplodeDownloader(this._yt);

  final YoutubeExplode _yt;

  @override
  String get name => 'youtube_explode';

  @override
  Future<String> download(
    String videoId, {
    required String title,
    required String outputDir,
    required void Function(double) onProgress,
    CancelToken? cancelToken,
  }) async {
    // youtube_explode_dart không có timeout riêng: luồng bị treo (mạng chập
    // chờn, nhà mạng can thiệp...) sẽ chờ mãi thay vì báo lỗi.
    final manifest = await _yt.videos.streamsClient
        .getManifest(videoId)
        .timeout(const Duration(seconds: 20));
    final audioStreams = manifest.audioOnly.toList();

    if (audioStreams.isEmpty) throw Exception('Không tìm thấy luồng âm thanh');

    // Ưu tiên MP4/AAC (phát native trên Android) hơn WebM/Opus
    final mp4Streams = audioStreams
        .where((s) => s.container.name.toLowerCase() == 'mp4')
        .toList();
    final candidates = mp4Streams.isNotEmpty ? mp4Streams : audioStreams;
    final AudioOnlyStreamInfo chosen = candidates.reduce(
        (a, b) => a.bitrate.bitsPerSecond >= b.bitrate.bitsPerSecond ? a : b);

    final ext = chosen.container.name.toLowerCase() == 'mp4' ? 'm4a' : 'webm';
    final filePath = p.join(outputDir, '${_safeName(title)}.$videoId.$ext');

    // Phải tải qua HTTP client của youtube_explode_dart: URL luồng gắn với
    // session của client đó, client khác sẽ bị YouTube trả 403.
    final total = chosen.size.totalBytes;
    var received = 0;
    final file = File(filePath);
    final sink = file.openWrite();
    final stream = _yt.videos.streamsClient.get(chosen);
    final completer = Completer<void>();
    late final StreamSubscription<List<int>> sub;

    // Luồng cũng không tự timeout: không nhận được byte nào trong 20s thì báo lỗi.
    Timer? stallTimer;
    void resetStallTimer() {
      stallTimer?.cancel();
      stallTimer = Timer(const Duration(seconds: 20), () {
        if (completer.isCompleted) return;
        sub.cancel();
        sink.close();
        completer.completeError(TimeoutException('Stalled download stream'));
      });
    }

    void finishWithCancel() {
      if (completer.isCompleted) return;
      stallTimer?.cancel();
      sub.cancel();
      sink.close();
      completer.completeError(_cancelled(cancelToken));
    }

    cancelToken?.whenCancel.then((_) => finishWithCancel());

    resetStallTimer();
    sub = stream.listen(
      (chunk) {
        resetStallTimer();
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress(received / total);
      },
      onDone: () async {
        if (completer.isCompleted) return;
        stallTimer?.cancel();
        await sink.close();
        completer.complete();
      },
      onError: (Object e, StackTrace st) {
        if (completer.isCompleted) return;
        stallTimer?.cancel();
        sink.close();
        completer.completeError(e, st);
      },
      cancelOnError: true,
    );

    try {
      await completer.future;
    } catch (_) {
      if (await file.exists()) await file.delete();
      rethrow;
    }
    return filePath;
  }

  String _safeName(String name) =>
      name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_').trim();
}

/// Engine yt-dlp + FFmpeg (native Android), luôn ra `.m4a`.
class YtDlpDownloader implements AudioDownloader {
  YtDlpDownloader(this._service);

  final YtDlpService _service;

  @override
  String get name => 'yt-dlp';

  @override
  Future<String> download(
    String videoId, {
    required String title,
    required String outputDir,
    required void Function(double) onProgress,
    CancelToken? cancelToken,
  }) async {
    if (!_service.isSupported) {
      throw UnsupportedError('yt-dlp chỉ khả dụng trên Android');
    }
    if (cancelToken?.isCancelled ?? false) throw _cancelled(cancelToken);

    final taskId = '$videoId-${DateTime.now().microsecondsSinceEpoch}';
    cancelToken?.whenCancel.then((_) => _service.cancel(taskId));

    try {
      return await _service.downloadAudio(
        url: 'https://www.youtube.com/watch?v=$videoId',
        outputDir: outputDir,
        taskId: taskId,
        videoId: videoId,
        onProgress: onProgress,
      );
    } on PlatformException catch (e) {
      if (e.code == 'CANCELLED') throw _cancelled(cancelToken);
      rethrow;
    }
  }
}

/// Thử [primary]; lỗi (trừ khi người dùng huỷ) thì chuyển sang [fallback].
class FallbackDownloader implements AudioDownloader {
  FallbackDownloader(this.primary, this.fallback);

  final AudioDownloader primary;
  final AudioDownloader fallback;

  @override
  String get name => '${primary.name}->${fallback.name}';

  @override
  Future<String> download(
    String videoId, {
    required String title,
    required String outputDir,
    required void Function(double) onProgress,
    CancelToken? cancelToken,
  }) async {
    try {
      final path = await primary.download(videoId,
          title: title,
          outputDir: outputDir,
          onProgress: onProgress,
          cancelToken: cancelToken);
      debugPrint('Tải $videoId bằng ${primary.name}');
      return path;
    } catch (e) {
      final cancelled = (cancelToken?.isCancelled ?? false) ||
          (e is DioException && CancelToken.isCancel(e));
      if (cancelled) rethrow;
      debugPrint('${primary.name} lỗi ($e), chuyển sang ${fallback.name}');
      onProgress(0);
      try {
        final path = await fallback.download(videoId,
            title: title,
            outputDir: outputDir,
            onProgress: onProgress,
            cancelToken: cancelToken);
        debugPrint('Tải $videoId bằng ${fallback.name}');
        return path;
      } catch (e2) {
        final cancelled2 = (cancelToken?.isCancelled ?? false) ||
            (e2 is DioException && CancelToken.isCancel(e2));
        if (cancelled2) rethrow;
        // Không để lỗi của engine dự phòng che mất lý do thật của engine chính.
        throw AllEnginesFailed(
            primaryName: primary.name,
            primaryError: e,
            fallbackName: fallback.name,
            fallbackError: e2);
      }
    }
  }
}

/// Cả engine chính lẫn dự phòng đều lỗi; giữ cả hai lỗi để báo người dùng.
class AllEnginesFailed implements Exception {
  const AllEnginesFailed({
    required this.primaryName,
    required this.primaryError,
    required this.fallbackName,
    required this.fallbackError,
  });

  final String primaryName;
  final Object primaryError;
  final String fallbackName;
  final Object fallbackError;

  @override
  String toString() =>
      'AllEnginesFailed($primaryName: $primaryError; $fallbackName: $fallbackError)';
}
