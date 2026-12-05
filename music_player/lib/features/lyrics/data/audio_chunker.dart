import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class AudioChunk {
  const AudioChunk({
    required this.path,
    required this.offsetMs,
    required this.durationMs,
  });

  final String path;
  final int offsetMs;
  final int durationMs;
}

/// Đoạn âm thanh ngắn cắt theo mốc ([AudioChunker.cutRange]).
class AudioClip {
  const AudioClip({
    required this.path,
    required this.actualStartMs,
    required this.durationMs,
  });

  final String path;

  /// Thời điểm (trong bài gốc) của sample đầu tiên thật sự được ghi; 0 giây của clip = mốc này.
  final int actualStartMs;
  final int durationMs;
}

/// Cắt file nhạc `.m4a` thành các đoạn ngắn (mặc định 60 giây) bằng MediaExtractor/MediaMuxer
/// native của Android để model AI nhẹ (`flash-lite`) căn nhịp chuẩn đều cả bài.
class AudioChunker {
  AudioChunker._();

  static const _channel =
      MethodChannel('com.daotrongdung.music_player/audio_tools');

  static Future<({List<AudioChunk> chunks, Directory tempDir})?> splitToChunks(
    String filePath, {
    int chunkSeconds = 60,
  }) async {
    if (!Platform.isAndroid) return null;
    final tmpBase = await getTemporaryDirectory();
    final workDir = Directory(
      p.join(tmpBase.path, 'ai_chunks_${DateTime.now().microsecondsSinceEpoch}'),
    );
    await workDir.create(recursive: true);

    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'splitAudioChunks',
        {
          'filePath': filePath,
          'outputDir': workDir.path,
          'chunkSeconds': chunkSeconds,
        },
      );
      if (raw == null || raw.isEmpty) {
        await _cleanup(workDir);
        return null;
      }
      final chunks = <AudioChunk>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final path = item['path'];
        final offsetMs = item['offsetMs'];
        final durationMs = item['durationMs'];
        if (path is String && offsetMs is int && durationMs is int) {
          chunks.add(AudioChunk(
            path: path,
            offsetMs: offsetMs,
            durationMs: durationMs,
          ));
        }
      }
      if (chunks.isEmpty) {
        await _cleanup(workDir);
        return null;
      }
      return (chunks: chunks, tempDir: workDir);
    } catch (e) {
      debugPrint('Cắt khúc audio thất bại (sẽ fallback toàn bài): $e');
      await _cleanup(workDir);
      return null;
    }
  }

  /// Cắt đoạn [startMs, endMs) của [filePath] (chỉ AAC/m4a) ra một file trong [outDir].
  /// Trả null khi định dạng không hỗ trợ hoặc có lỗi native; người gọi dùng dự phòng cả file.
  static Future<AudioClip?> cutRange(
    String filePath, {
    required int startMs,
    required int endMs,
    required Directory outDir,
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      final outPath = p.join(
        outDir.path,
        'clip_${DateTime.now().microsecondsSinceEpoch}.m4a',
      );
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'cutAudioRange',
        {
          'filePath': filePath,
          'outPath': outPath,
          'startMs': startMs,
          'endMs': endMs,
        },
      );
      if (raw == null) return null;
      final path = raw['path'];
      final actualStartMs = raw['actualStartMs'];
      final durationMs = raw['durationMs'];
      if (path is String && actualStartMs is int && durationMs is int) {
        return AudioClip(
          path: path,
          actualStartMs: actualStartMs,
          durationMs: durationMs,
        );
      }
      return null;
    } catch (e) {
      debugPrint('Cắt đoạn audio thất bại (sẽ dùng cả file): ${e.runtimeType}');
      return null;
    }
  }

  /// Thư mục tạm riêng cho các clip; người gọi phải dọn bằng [cleanupDir].
  static Future<Directory> createTempDir(String prefix) async {
    final tmpBase = await getTemporaryDirectory();
    return Directory(
      p.join(tmpBase.path, '${prefix}_${DateTime.now().microsecondsSinceEpoch}'),
    ).create(recursive: true);
  }

  static Future<void> cleanupDir(Directory dir) => _cleanup(dir);

  static Future<void> _cleanup(Directory dir) async {
    try {
      if (dir.existsSync()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
