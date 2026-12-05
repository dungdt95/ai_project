import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/player_provider.dart';
import '../data/local_music_repo.dart';
import '../domain/song.dart';

/// Gỡ [song] khỏi thư viện: hàng đợi player → Hive → mọi playlist → state.
/// Dùng chung cho xoá thủ công và dọn bài mất file. Thứ tự quan trọng: phải gỡ
/// khỏi hàng đợi trước khi xoá file.
Future<void> removeSongFromLibrary(
  WidgetRef ref,
  LocalMusicRepo repo,
  Song song, {
  bool deleteFile = false,
}) async {
  await ref.read(playerProvider.notifier).removeFromQueue(song.filePath);
  await repo.removeSong(song, deleteFile: deleteFile);
  await ref.read(playlistProvider.notifier).removeSongEverywhere(song.id);
  ref.read(libraryProvider.notifier).removeSong(song.id);
}

/// Liệt kê [missing] và hỏi trước khi gỡ. Không bao giờ xoá file (file đã mất).
/// Trả số bài đã gỡ.
Future<int> confirmAndRemoveMissing(
  BuildContext context,
  WidgetRef ref,
  LocalMusicRepo repo,
  List<Song> missing,
) async {
  if (missing.isEmpty) return 0;
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _MissingSongsDialog(missing: missing),
  );
  if (ok != true) return 0;
  var removed = 0;
  for (final song in missing) {
    if (!context.mounted) break;
    try {
      await removeSongFromLibrary(ref, repo, song);
      removed++;
    } catch (e) {
      debugPrint('Không gỡ được bài ${song.id}: $e');
    }
  }
  return removed;
}

class _MissingSongsDialog extends StatelessWidget {
  const _MissingSongsDialog({required this.missing});
  final List<Song> missing;

  static const _maxShown = 10;

  @override
  Widget build(BuildContext context) {
    final shown = missing.take(_maxShown).toList();
    final rest = missing.length - shown.length;
    return AlertDialog(
      backgroundColor: const Color(0xFF282828),
      title: Text('${missing.length} bài không còn file'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'File của các bài sau không còn trên máy (có thể thẻ nhớ đang tháo). '
              'Gỡ khỏi thư viện sẽ xoá bài khỏi mọi playlist; không file nào bị xoá.',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 10),
            for (final s in shown)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text('• ${s.title} – ${s.artist}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 13)),
              ),
            if (rest > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('và $rest bài khác',
                    style: const TextStyle(color: Colors.white54, fontSize: 13)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Để sau', style: TextStyle(color: Colors.white54)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Gỡ khỏi thư viện',
              style: TextStyle(color: Colors.redAccent)),
        ),
      ],
    );
  }
}
