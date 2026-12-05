import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/audio/player_provider.dart';
import '../../data/media_export_service.dart';
import '../../domain/song.dart';
import '../export_songs.dart';
import 'edit_song_dialog.dart';

class SongTile extends ConsumerWidget {
  const SongTile({
    super.key,
    required this.song,
    required this.isPlaying,
    required this.onTap,
    this.onRemove,
    this.removeLabel = 'Xoá khỏi thư viện',
  });

  final Song song;
  final bool isPlaying;
  final VoidCallback onTap;
  /// null: không hiện mục xoá (danh sách tự động chỉ đọc).
  final VoidCallback? onRemove;
  final String removeLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(playlistProvider);
    final exportable =
        isSongExportable(song, ref.watch(appMusicDirPathProvider).valueOrNull);

    return ListTile(
      leading: _Artwork(path: song.artworkPath, isPlaying: isPlaying),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isPlaying ? const Color(0xFF1DB954) : Colors.white,
          fontWeight: isPlaying ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      subtitle: Text(
        song.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white54, fontSize: 12),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (song.isFavorite)
            const Padding(
              padding: EdgeInsets.only(right: 6),
              child: Icon(Icons.favorite, color: Color(0xFF1DB954), size: 14),
            ),
          Text(song.durationLabel,
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
          PopupMenuButton<String>(
            color: const Color(0xFF282828),
            icon: const Icon(Icons.more_vert, color: Colors.white38, size: 18),
            onSelected: (v) async {
              if (v == 'next' || v == 'queue') {
                final n = ref.read(playerProvider.notifier);
                final r = v == 'next' ? await n.playNext(song) : await n.addToQueue(song);
                final msg = _queueMessage(v == 'next', r);
                if (msg != null && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(msg), duration: const Duration(seconds: 1)),
                  );
                }
              } else if (v == 'edit') {
                final r = await showEditSongDialog(context, song);
                if (r == null || !context.mounted) return;
                final updated = ref
                    .read(libraryProvider.notifier)
                    .updateMetadata(song.id, title: r.title, artist: r.artist);
                if (updated != null) {
                  ref.read(playerProvider.notifier).refreshSongInfo(updated);
                }
              } else if (v == 'export') {
                // Lấy container trước khi await: tile có thể bị dựng lại khi thư viện đổi.
                final container = ProviderScope.containerOf(context, listen: false);
                final r = await exportSongToMusic(container, MediaExportService(), song);
                final msg = exportOutcomeMessage(r);
                if (msg != null && context.mounted) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(msg)));
                }
              } else if (v == 'favorite') {
                await ref.read(libraryProvider.notifier).toggleFavorite(song.id);
              } else if (v == 'remove') {
                onRemove?.call();
              } else if (v.startsWith('pl:')) {
                final playlistId = v.substring(3);
                await ref.read(playlistProvider.notifier).addSong(playlistId, song.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Đã thêm vào playlist'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                }
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'next',
                child: Row(children: [
                  Icon(Icons.playlist_play, color: Colors.white70, size: 18),
                  SizedBox(width: 8),
                  Text('Phát tiếp theo', style: TextStyle(color: Colors.white)),
                ]),
              ),
              const PopupMenuItem(
                value: 'queue',
                child: Row(children: [
                  Icon(Icons.queue_music, color: Colors.white70, size: 18),
                  SizedBox(width: 8),
                  Text('Thêm vào hàng đợi', style: TextStyle(color: Colors.white)),
                ]),
              ),
              PopupMenuItem(
                value: 'favorite',
                child: Row(children: [
                  Icon(song.isFavorite ? Icons.favorite : Icons.favorite_border,
                      color: Colors.white70, size: 18),
                  const SizedBox(width: 8),
                  Text(song.isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
                      style: const TextStyle(color: Colors.white)),
                ]),
              ),
              const PopupMenuItem(
                value: 'edit',
                child: Row(children: [
                  Icon(Icons.edit_outlined, color: Colors.white70, size: 18),
                  SizedBox(width: 8),
                  Text('Sửa thông tin', style: TextStyle(color: Colors.white)),
                ]),
              ),
              if (exportable)
                const PopupMenuItem(
                  value: 'export',
                  child: Row(children: [
                    Icon(Icons.drive_file_move_outline, color: Colors.white70, size: 18),
                    SizedBox(width: 8),
                    Text('Lưu ra thư mục Music', style: TextStyle(color: Colors.white)),
                  ]),
                ),
              const PopupMenuDivider(),
              // Add to playlist submenu
              if (playlists.isNotEmpty) ...[
                const PopupMenuItem(
                  enabled: false,
                  height: 28,
                  child: Text('Thêm vào playlist',
                      style: TextStyle(color: Colors.white38, fontSize: 11)),
                ),
                ...playlists.map((p) => PopupMenuItem(
                  value: 'pl:${p.id}',
                  child: Text(p.name, style: const TextStyle(color: Colors.white)),
                )),
                const PopupMenuDivider(),
              ],
              if (onRemove != null)
                PopupMenuItem(
                  value: 'remove',
                  child: Row(children: [
                    const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18),
                    const SizedBox(width: 8),
                    Text(removeLabel, style: const TextStyle(color: Colors.white)),
                  ]),
                ),
            ],
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({this.path, required this.isPlaying});
  final String? path;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    Widget art;
    if (path != null) {
      art = Image.file(
        File(path!),
        fit: BoxFit.cover,
        cacheWidth: 144,
        errorBuilder: (_, __, ___) => const _ArtPlaceholder(),
      );
    } else {
      art = const _ArtPlaceholder();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: 48, height: 48,
        child: Stack(children: [
          Positioned.fill(child: art),
          if (isPlaying)
            Positioned.fill(
              child: Container(
                color: Colors.black45,
                child: const Icon(Icons.equalizer, color: Color(0xFF1DB954)),
              ),
            ),
        ]),
      ),
    );
  }
}

class _ArtPlaceholder extends StatelessWidget {
  const _ArtPlaceholder();

  @override
  Widget build(BuildContext context) => Container(
        color: const Color(0xFF333333),
        child: const Icon(Icons.music_note, color: Colors.white38, size: 28),
      );
}

/// Thông báo cho kết quả thao tác hàng đợi; null nếu không cần báo.
String? _queueMessage(bool playNext, QueueAddResult r) => switch (r) {
      QueueAddResult.duplicate => 'Bài đã có trong hàng đợi',
      QueueAddResult.missingFile => 'Không tìm thấy file bài hát',
      QueueAddResult.added => playNext ? 'Sẽ phát tiếp theo' : 'Đã thêm vào hàng đợi',
      QueueAddResult.moved => 'Sẽ phát tiếp theo',
      QueueAddResult.started || QueueAddResult.unchanged => null,
    };
