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

  static Future<void> cleanupDir(Directory dir) => _cleanup(dir);

  static Future<void> _cleanup(Directory dir) async {
    try {
      if (dir.existsSync()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
