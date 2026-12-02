import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';

/// Bọc MethodChannel/EventChannel của `YoutubeDlChannel.kt` (yt-dlp + FFmpeg).
/// Mã lỗi (PlatformException.code): INIT_FAILED, DOWNLOAD_FAILED, CANCELLED, COMMAND_FAILED.
class YtDlpService {
  YtDlpService();

  static const _method = MethodChannel('com.daotrongdung.music_player/ytdlp');
  static const _events =
      EventChannel('com.daotrongdung.music_player/ytdlp_progress');

  // MỘT stream dùng chung cho mọi lượt tải. Gọi receiveBroadcastStream() mỗi lượt
  // sẽ ghi đè handler của kênh; lượt xong trước gửi `cancel` làm native bỏ eventSink
  // → các lượt tải song song khác mất tiến độ.
  static final Stream<dynamic> _progress = _events.receiveBroadcastStream();

  /// Lõi yt-dlp chỉ có trên Android (test/desktop dùng youtube_explode).
  bool get isSupported => Platform.isAndroid;

  /// Tải audio về [outputDir] dạng `.m4a`, trả đường dẫn file cuối cùng.
  /// [onProgress] nhận 0..1 chỉ cho đúng [taskId].
  Future<String> downloadAudio({
    required String url,
    required String outputDir,
    required String taskId,
    String? videoId,
    required void Function(double progress) onProgress,
  }) async {
    // Đăng ký nghe trước khi gọi lệnh để không lỡ sự kiện đầu tiên.
    final sub = _progress.listen((event) {
      if (event is Map && event['taskId'] == taskId) {
        final progress = event['progress'];
        if (progress is num) onProgress(progress.toDouble().clamp(0.0, 1.0));
      }
    }, onError: (Object _) {});
    try {
      final path = await _method.invokeMethod<String>('downloadAudio', {
        'url': url,
        'outputDir': outputDir,
        'taskId': taskId,
        'videoId': videoId,
      });
      if (path == null || path.isEmpty) {
        throw PlatformException(
            code: 'DOWNLOAD_FAILED', message: 'yt-dlp không trả đường dẫn file');
      }
      return path;
    } finally {
      await sub.cancel();
    }
  }

  Future<void> cancel(String taskId) async {
    try {
      await _method.invokeMethod<bool>('cancelDownload', {'taskId': taskId});
    } on PlatformException {
      // Huỷ là best-effort: tiến trình có thể đã kết thúc.
    }
  }

  /// Trả `DONE` hoặc `ALREADY_UP_TO_DATE`.
  Future<String> update() async =>
      await _method.invokeMethod<String>('updateYtDlp') ?? 'ALREADY_UP_TO_DATE';

  Future<String> version() async =>
      await _method.invokeMethod<String>('version') ?? '';
}
