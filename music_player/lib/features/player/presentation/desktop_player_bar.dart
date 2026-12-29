import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/playback_speed.dart';
import '../../../core/audio/player_provider.dart';
import '../../library/domain/song.dart';
import 'now_playing_screen.dart';

/// Thanh phát nhạc toàn chiều rộng ở đáy màn hình dành cho giao diện PC / màn rộng.
class DesktopPlayerBar extends ConsumerWidget {
  const DesktopPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final song = ref.watch(playerProvider.select((s) => s.currentSong));

    return Container(
      height: 84,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: const BoxDecoration(
        color: Color(0xFF181818),
        border: Border(top: BorderSide(color: Colors.white12)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: _LeftSongInfo(song: song),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: _CenterTransport(hasSong: song != null),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: _RightExtras(hasSong: song != null),
          ),
        ],
      ),
    );
  }
}

class _LeftSongInfo extends ConsumerWidget {
  const _LeftSongInfo({required this.song});
  final Song? song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = song;
    if (current == null) {
      return Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: const SizedBox(
              width: 52,
              height: 52,
              child: _ArtPlaceholder(),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Chưa chọn bài hát',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        GestureDetector(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 52,
              height: 52,
              child: current.artworkPath != null
                  ? Image.file(
                      File(current.artworkPath!),
                      fit: BoxFit.cover,
                      cacheWidth: 160,
                      errorBuilder: (_, __, ___) => const _ArtPlaceholder(),
                    )
                  : const _ArtPlaceholder(),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                current.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                current.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
        _DesktopFavoriteButton(songId: current.id),
      ],
    );
  }
}

class _DesktopFavoriteButton extends ConsumerWidget {
  const _DesktopFavoriteButton({required this.songId});
  final String songId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fav = ref.watch(
      libraryProvider.select(
        (l) => l.where((s) => s.id == songId).firstOrNull?.isFavorite ?? false,
      ),
    );
    return IconButton(
      tooltip: fav ? 'Bỏ yêu thích' : 'Yêu thích',
      icon: Icon(
        fav ? Icons.favorite : Icons.favorite_border,
        color: fav ? const Color(0xFF1DB954) : Colors.white60,
        size: 20,
      ),
      onPressed: () =>
          ref.read(libraryProvider.notifier).toggleFavorite(songId),
    );
  }
}

class _CenterTransport extends ConsumerWidget {
  const _CenterTransport({required this.hasSong});
  final bool hasSong;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final shuffle = ref.watch(playerProvider.select((s) => s.shuffle));
    final repeatMode = ref.watch(playerProvider.select((s) => s.repeatMode));
    final notifier = ref.read(playerProvider.notifier);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Xáo trộn',
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(
                    Icons.shuffle,
                    size: 19,
                    color: shuffle ? const Color(0xFF1DB954) : Colors.white54,
                  ),
                  onPressed: hasSong ? notifier.toggleShuffle : null,
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Bài trước',
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.skip_previous,
                      color: Colors.white, size: 24),
                  onPressed: hasSong ? notifier.previous : null,
                ),
                const SizedBox(width: 10),
                InkWell(
                  onTap: hasSong ? notifier.togglePlay : null,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hasSong ? const Color(0xFF1DB954) : Colors.white24,
                    ),
                    child: Icon(
                      isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton(
                  tooltip: 'Bài sau',
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.skip_next,
                      color: Colors.white, size: 24),
                  onPressed: hasSong ? notifier.next : null,
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Lặp lại',
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(
                    repeatMode == AudioServiceRepeatMode.one
                        ? Icons.repeat_one
                        : Icons.repeat,
                    size: 19,
                    color: repeatMode != AudioServiceRepeatMode.none
                        ? const Color(0xFF1DB954)
                        : Colors.white54,
                  ),
                  onPressed: hasSong ? notifier.cycleRepeat : null,
                ),
              ],
            ),
            const SizedBox(height: 2),
            _DesktopSeekBar(enabled: hasSong),
          ],
        ),
      ),
    );
  }
}

/// Chỉ widget này watch `playerPositionProvider` để tránh rebuild cả player bar.
class _DesktopSeekBar extends ConsumerStatefulWidget {
  const _DesktopSeekBar({required this.enabled});
  final bool enabled;

  @override
  ConsumerState<_DesktopSeekBar> createState() => _DesktopSeekBarState();
}

class _DesktopSeekBarState extends ConsumerState<_DesktopSeekBar> {
  double? _dragging;

  String _fmt(Duration d) {
    final totalSec = d.inSeconds < 0 ? 0 : d.inSeconds;
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final duration = ref.watch(playerProvider.select((s) => s.duration));
    final position =
        ref.watch(playerPositionProvider).valueOrNull ?? Duration.zero;
    final total =
        duration.inMilliseconds.toDouble().clamp(1.0, double.infinity);
    final pos =
        (_dragging ?? position.inMilliseconds.toDouble()).clamp(0.0, total);

    return Row(
      children: [
        SizedBox(
          width: 40,
          child: Text(
            _fmt(Duration(milliseconds: pos.toInt())),
            textAlign: TextAlign.right,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: SizedBox(
            height: 22,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                activeTrackColor: const Color(0xFF1DB954),
                inactiveTrackColor: Colors.white24,
                thumbColor: Colors.white,
                overlayColor: Colors.white24,
              ),
              child: Slider(
                value: widget.enabled ? pos : 0,
                min: 0,
                max: widget.enabled ? total : 1,
                onChanged: widget.enabled
                    ? (v) => setState(() => _dragging = v)
                    : null,
                onChangeEnd: widget.enabled
                    ? (v) {
                        ref
                            .read(playerProvider.notifier)
                            .seek(Duration(milliseconds: v.toInt()));
                        setState(() => _dragging = null);
                      }
                    : null,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 40,
          child: Text(
            _fmt(duration),
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ),
      ],
    );
  }
}

class _RightExtras extends ConsumerStatefulWidget {
  const _RightExtras({required this.hasSong});
  final bool hasSong;

  @override
  ConsumerState<_RightExtras> createState() => _RightExtrasState();
}

class _RightExtrasState extends ConsumerState<_RightExtras> {
  double _lastNonZeroVolume = 1.0;

  @override
  Widget build(BuildContext context) {
    final speed = ref.watch(playerProvider.select((s) => s.speed));
    final handler = ref.watch(audioHandlerProvider);

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        PopupMenuButton<double>(
          tooltip: 'Tốc độ phát',
          color: const Color(0xFF282828),
          initialValue: speed,
          onSelected: (v) => ref.read(playerProvider.notifier).setSpeed(v),
          itemBuilder: (_) => [
            for (final v in playbackSpeeds)
              PopupMenuItem<double>(
                value: v,
                child: Text(
                  v == 1.0 ? '1.0x (bình thường)' : speedLabel(v),
                  style: TextStyle(
                    color: v == speed ? const Color(0xFF1DB954) : Colors.white,
                  ),
                ),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Text(
              speedLabel(speed),
              style: TextStyle(
                color: speed == 1.0 ? Colors.white70 : const Color(0xFF1DB954),
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Đang phát & Lời Karaoke',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.lyrics_outlined,
              color: Colors.white70, size: 20),
          onPressed: widget.hasSong
              ? () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
                  )
              : null,
        ),
        Flexible(
          child: StreamBuilder<double>(
            stream: handler.volumeStream,
            initialData: handler.volume,
            builder: (context, snap) {
              final vol = (snap.data ?? handler.volume).clamp(0.0, 1.0);
              if (vol > 0) _lastNonZeroVolume = vol;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: vol == 0 ? 'Bật tiếng' : 'Tắt tiếng',
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: Icon(
                      vol == 0
                          ? Icons.volume_off
                          : vol < 0.5
                              ? Icons.volume_down
                              : Icons.volume_up,
                      color: Colors.white70,
                      size: 20,
                    ),
                    onPressed: () {
                      final next = vol == 0 ? _lastNonZeroVolume : 0.0;
                      handler.setVolume(next);
                    },
                  ),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 100),
                      child: SizedBox(
                        height: 24,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 5),
                            overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 10),
                            activeTrackColor: const Color(0xFF1DB954),
                            inactiveTrackColor: Colors.white24,
                            thumbColor: Colors.white,
                          ),
                          child: Slider(
                            value: vol,
                            min: 0.0,
                            max: 1.0,
                            onChanged: handler.setVolume,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ArtPlaceholder extends StatelessWidget {
  const _ArtPlaceholder();

  @override
  Widget build(BuildContext context) => Container(
        color: const Color(0xFF333333),
        child: const Icon(Icons.music_note, color: Colors.white38, size: 24),
      );
}
