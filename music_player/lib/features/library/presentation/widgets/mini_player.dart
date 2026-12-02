import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/audio/player_provider.dart';

class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final song = ref.watch(playerProvider.select((s) => s.currentSong));
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    if (song == null) return const SizedBox.shrink();

    return GestureDetector(
      onTap: onTap,
      // Vuốt trái → bài kế, vuốt phải → bài trước; ngưỡng vận tốc tránh kích hoạt nhầm.
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 300) return;
        final player = ref.read(playerProvider.notifier);
        v < 0 ? player.next() : player.previous();
      },
      child: Container(
        color: const Color(0xFF181818),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _MiniProgress(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  // Artwork
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: SizedBox(
                      width: 40, height: 40,
                      child: song.artworkPath != null
                          ? Image.file(
                              File(song.artworkPath!),
                              fit: BoxFit.cover,
                              cacheWidth: 120,
                              errorBuilder: (_, __, ___) => const _ArtPlaceholder(),
                            )
                          : const _ArtPlaceholder(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13,
                                fontWeight: FontWeight.w600)),
                        Text(song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white54, fontSize: 11)),
                      ],
                    ),
                  ),
                  // Controls
                  IconButton(
                    icon: Icon(
                      isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                    ),
                    onPressed: () => ref.read(playerProvider.notifier).togglePlay(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next, color: Colors.white),
                    onPressed: () => ref.read(playerProvider.notifier).next(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thanh tiến độ mỏng: widget duy nhất của mini player watch vị trí phát.
class _MiniProgress extends ConsumerWidget {
  const _MiniProgress();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final duration = ref.watch(playerProvider.select((s) => s.duration));
    final position = ref.watch(playerPositionProvider).valueOrNull ?? Duration.zero;
    final total = duration.inMilliseconds;
    return LinearProgressIndicator(
      value: total > 0 ? (position.inMilliseconds / total).clamp(0.0, 1.0) : 0,
      minHeight: 2,
      backgroundColor: Colors.white12,
      valueColor: const AlwaysStoppedAnimation(Color(0xFF1DB954)),
    );
  }
}

class _ArtPlaceholder extends StatelessWidget {
  const _ArtPlaceholder();

  @override
  Widget build(BuildContext context) => Container(
        color: const Color(0xFF333333),
        child: const Icon(Icons.music_note, color: Colors.white38, size: 22),
      );
}
