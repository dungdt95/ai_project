import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/player_provider.dart';
import '../../../core/util/vi_normalize.dart';
import '../../player/presentation/now_playing_screen.dart';
import '../domain/song.dart';
import '../domain/song_groups.dart';
import 'widgets/play_feedback.dart';
import 'widgets/song_tile.dart';

/// Danh sách bài của một nghệ sĩ/album (chỉ đọc). Nhóm được tính lại từ thư viện
/// theo khoá đã fold nên tự cập nhật khi thư viện đổi.
class SongGroupScreen extends ConsumerWidget {
  const SongGroupScreen({super.key, required this.group, required this.byArtist});

  final SongGroup group;
  final bool byArtist;

  Future<void> _play(BuildContext context, WidgetRef ref, List<Song> songs, int index,
      {bool shuffle = false}) async {
    final notifier = ref.read(playerProvider.notifier);
    if (shuffle && !ref.read(playerProvider).shuffle) await notifier.toggleShuffle();
    final result = await notifier.playSong(songs, index);
    if (context.mounted && showPlayFeedback(context, result)) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = foldVietnamese(group.name);
    final all = ref.watch(libraryProvider);
    final groups = byArtist ? groupByArtist(all) : groupByAlbum(all);
    final songs = groups
            .where((g) => foldVietnamese(g.name) == key)
            .map((g) => g.songs)
            .firstOrNull ??
        const <Song>[];
    final playingId =
        ref.watch(playerProvider.select((s) => s.isPlaying ? s.currentSong?.id : null));

    return Scaffold(
      appBar: AppBar(title: Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: songs.isEmpty
          ? const Center(
              child: Text('Không còn bài nào.', style: TextStyle(color: Colors.white38)))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _play(context, ref, songs, 0),
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Phát tất cả'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1DB954),
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _play(
                              context, ref, songs, Random().nextInt(songs.length),
                              shuffle: true),
                          icon: const Icon(Icons.shuffle),
                          label: const Text('Phát ngẫu nhiên'),
                          style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF1DB954)),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: songs.length,
                    itemBuilder: (ctx, i) => SongTile(
                      song: songs[i],
                      isPlaying: playingId == songs[i].id,
                      onTap: () => _play(ctx, ref, songs, i),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
