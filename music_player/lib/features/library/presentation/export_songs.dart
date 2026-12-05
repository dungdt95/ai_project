import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/player_provider.dart';
import '../../../core/storage/app_dirs.dart';
import '../data/media_export_service.dart';
import '../domain/song.dart';

/// Đường dẫn thư mục nhạc riêng của app; cache để menu quyết định đồng bộ bài nào
/// đủ điều kiện chuyển (không đọc đĩa trong `build`).
final appMusicDirPathProvider =
    FutureProvider<String>((_) async => (await AppDirs.musicDir()).path);

/// Hàm dùng chung: bài có nằm trong thư mục app không (null khi chưa biết đường dẫn).
bool isSongExportable(Song song, String? appMusicDir) =>
    appMusicDir != null && isAppOwnedFile(song.filePath, appMusicDir);

String? exportOutcomeMessage(ExportResult r) => switch (r.outcome) {
      ExportOutcome.done => 'Đã lưu ra thư mục Music/MusicPlayer',
      ExportOutcome.playing => 'Hãy dừng hoặc đổi bài trước khi chuyển',
      ExportOutcome.notApplicable => 'Bài này không nằm trong thư mục riêng của app',
      ExportOutcome.unsupported ||
      ExportOutcome.failed =>
        r.message ?? 'Không chuyển được bài hát',
    };

enum ExportOutcome { done, playing, notApplicable, unsupported, failed }

class ExportResult {
  const ExportResult(this.outcome, [this.message]);
  final ExportOutcome outcome;

  /// Câu tiếng Việt khi [outcome] là `failed`.
  final String? message;
}

/// Chuyển [song] từ thư mục riêng của app ra `Music/MusicPlayer/` (di chuyển:
/// chép → đổi `filePath` giữ nguyên `id` → cập nhật hàng đợi → xoá bản cũ).
///
/// Bài đang là bài hiện tại của player (đang phát hoặc tạm dừng) bị từ chối.
/// File cũ chỉ bị xoá khi mọi bước trước đó thành công và nằm trong thư mục app.
Future<ExportResult> exportSongToMusic(
  ProviderContainer ref,
  MediaExportService service,
  Song song,
) async {
  final player = ref.read(playerProvider.notifier);
  if (!await service.isExportable(song)) {
    return const ExportResult(ExportOutcome.notApplicable);
  }
  if (player.isCurrentSong(song.id)) return const ExportResult(ExportOutcome.playing);

  final oldPath = song.filePath;
  final String newPath;
  try {
    newPath = await service.export(song);
  } on MediaExportException catch (e) {
    return ExportResult(
        e.unsupported ? ExportOutcome.unsupported : ExportOutcome.failed, e.message);
  }

  // Người dùng có thể bấm phát bài này trong lúc đang chép.
  if (player.isCurrentSong(song.id)) {
    return const ExportResult(ExportOutcome.playing);
  }

  try {
    final updated = await ref.read(libraryProvider.notifier).updateFilePath(song.id, newPath);
    if (updated == null) {
      return const ExportResult(ExportOutcome.failed, 'Bài hát không còn trong thư viện.');
    }
    await player.relocateQueueSong(updated);
  } catch (e) {
    // Giữ file cũ: hàng đợi có thể còn trỏ vào nó.
    debugPrint('Chuyển bài ${song.id} dở dang: $e');
    return const ExportResult(
        ExportOutcome.failed, 'Đã lưu ra thư mục Music nhưng chưa cập nhật xong thư viện.');
  }

  try {
    final f = File(oldPath);
    if (await f.exists()) await f.delete();
  } catch (e) {
    debugPrint('Không xoá được bản cũ $oldPath: $e');
  }
  return const ExportResult(ExportOutcome.done);
}
