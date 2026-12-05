import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/audio/player_provider.dart';
import '../../../player/presentation/now_playing_screen.dart';
import '../../domain/auto_playlists.dart';
import '../../domain/song.dart';
import '../widgets/play_feedback.dart';
import '../widgets/song_tile.dart';

IconData autoPlaylistIcon(AutoPlaylistKind kind) => switch (kind) {
      AutoPlaylistKind.favorites => Icons.favorite,
      AutoPlaylistKind.recent => Icons.history,
      AutoPlaylistKind.mostPlayed => Icons.trending_up,
    };

/// Playlist tự động: danh sách tính động từ thư viện, chỉ đọc (không xoá/sửa).
class AutoPlaylistScreen extends ConsumerWidget {
  const AutoPlaylistScreen({super.key, required this.kind});
  final AutoPlaylistKind kind;

  Future<void> _play(BuildContext context, WidgetRef ref, List<Song> songs, int index) async {
    final result = await ref.read(playerProvider.notifier).playSong(songs, index);
    if (context.mounted && showPlayFeedback(context, result)) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = selectAutoPlaylist(kind, ref.watch(libraryProvider));
    final playingId =
        ref.watch(playerProvider.select((s) => s.isPlaying ? s.currentSong?.id : null));

    return Scaffold(
      appBar: AppBar(
        title: Text(kind.title),
        actions: [
          if (songs.isNotEmpty)
            IconButton(
              tooltip: 'Phát tất cả',
              icon: const Icon(Icons.play_arrow),
              onPressed: () => _play(context, ref, songs, 0),
            ),
        ],
      ),
      body: songs.isEmpty
          ? Center(
              child: Text(_emptyText(kind),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white38)),
            )
          : ListView.builder(
              itemCount: songs.length,
              itemBuilder: (ctx, i) => SongTile(
                song: songs[i],
                isPlaying: playingId == songs[i].id,
                onTap: () => _play(ctx, ref, songs, i),
              ),
            ),
    );
  }

  static String _emptyText(AutoPlaylistKind kind) => switch (kind) {
        AutoPlaylistKind.favorites => 'Chưa có bài yêu thích.\nBấm biểu tượng tim khi đang nghe.',
        AutoPlaylistKind.recent => 'Chưa có bài nào được nghe.',
        AutoPlaylistKind.mostPlayed => 'Chưa có thống kê lượt nghe.',
      };
}
