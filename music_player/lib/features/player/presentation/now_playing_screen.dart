import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:palette_generator/palette_generator.dart';
import '../../../core/audio/playback_speed.dart';
import '../../../core/audio/player_provider.dart';
import '../../lyrics/presentation/lyrics_view.dart';
import 'sleep_timer_button.dart';

enum _NowPlayingMode { player, lyrics, queue }

class NowPlayingScreen extends ConsumerStatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  ConsumerState<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends ConsumerState<NowPlayingScreen> {
  static const _defaultBg = Color(0xFF1A3A2A);

  Color _bgColor = _defaultBg;
  String? _lastArtPath;
  _NowPlayingMode _mode = _NowPlayingMode.player;

  @override
  void initState() {
    super.initState();
    _updateBgColor(ref.read(playerProvider).currentSong?.artworkPath);
  }

  /// Chỉ tính palette khi đường dẫn ảnh bìa đổi; không có ảnh thì về màu mặc định.
  Future<void> _updateBgColor(String? artPath) async {
    if (artPath == _lastArtPath) return;
    _lastArtPath = artPath;

    if (artPath == null) {
      if (_bgColor != _defaultBg) setState(() => _bgColor = _defaultBg);
      return;
    }

    try {
      final file = File(artPath);
      if (!await file.exists()) throw const FileSystemException('missing');
      final gen = await PaletteGenerator.fromImageProvider(
        ResizeImage(FileImage(file), width: 100),
        size: const Size(100, 100),
      );
      if (!mounted || _lastArtPath != artPath) return;
      final color = gen.dominantColor?.color ?? gen.vibrantColor?.color;
      setState(() => _bgColor = color?.withValues(alpha: 0.85) ?? _defaultBg);
    } catch (_) {
      if (mounted && _lastArtPath == artPath) setState(() => _bgColor = _defaultBg);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      playerProvider.select((s) => s.currentSong?.artworkPath),
      (_, path) => _updateBgColor(path),
    );
    final state = ref.watch(playerProvider);
    final song = state.currentSong;

    if (song == null) {
      return const Scaffold(body: Center(child: Text('Không có bài hát')));
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down, size: 30),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Đang phát',
            style: TextStyle(fontSize: 14, color: Colors.white60)),
        centerTitle: true,
        actions: [
          const SleepTimerButton(),
          IconButton(
            tooltip: 'Lời bài hát (Karaoke)',
            icon: Icon(
              _mode == _NowPlayingMode.lyrics
                  ? Icons.lyrics
                  : Icons.lyrics_outlined,
              color: _mode == _NowPlayingMode.lyrics
                  ? const Color(0xFF1DB954)
                  : Colors.white60,
            ),
            onPressed: () => setState(() {
              _mode = _mode == _NowPlayingMode.lyrics
                  ? _NowPlayingMode.player
                  : _NowPlayingMode.lyrics;
            }),
          ),
          IconButton(
            tooltip: 'Danh sách phát',
            icon: Icon(
              _mode == _NowPlayingMode.queue
                  ? Icons.queue_music
                  : Icons.queue_music_outlined,
              color: _mode == _NowPlayingMode.queue
                  ? const Color(0xFF1DB954)
                  : Colors.white60,
            ),
            onPressed: () => setState(() {
              _mode = _mode == _NowPlayingMode.queue
                  ? _NowPlayingMode.player
                  : _NowPlayingMode.queue;
            }),
          ),
        ],
      ),
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_bgColor.withValues(alpha: 0.9), const Color(0xFF121212)],
          ),
        ),
        child: SafeArea(
          child: switch (_mode) {
            _NowPlayingMode.queue => _QueueView(state: state),
            _NowPlayingMode.lyrics => Column(
                children: [
                  Expanded(child: LyricsView(song: song)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: _Controls(state: state),
                  ),
                ],
              ),
            _NowPlayingMode.player => _PlayerView(state: state),
          },
        ),
      ),
    );
  }
}

// ── Main player view ──────────────────────────────────────────────────────────

class _PlayerView extends StatelessWidget {
  const _PlayerView({required this.state});
  final PlayerState state;

  @override
  Widget build(BuildContext context) {
    final song = state.currentSong!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          const SizedBox(height: 16),
          _AlbumArt(artPath: song.artworkPath, isPlaying: state.isPlaying),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(song.artist,
                        maxLines: 1,
                        style: const TextStyle(color: Colors.white60, fontSize: 15)),
                  ],
                ),
              ),
              _FavoriteButton(songId: song.id),
            ],
          ),
          const SizedBox(height: 24),
          const _SeekBar(),
          const SizedBox(height: 16),
          _Controls(state: state),
          const SizedBox(height: 16),
          Text('${state.currentIndex + 1} / ${state.queue.length}',
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
        ],
      ),
    );
  }
}

class _FavoriteButton extends ConsumerWidget {
  const _FavoriteButton({required this.songId});
  final String songId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fav = ref.watch(libraryProvider
        .select((l) => l.where((s) => s.id == songId).firstOrNull?.isFavorite ?? false));
    return IconButton(
      tooltip: fav ? 'Bỏ yêu thích' : 'Yêu thích',
      icon: Icon(fav ? Icons.favorite : Icons.favorite_border,
          color: fav ? const Color(0xFF1DB954) : Colors.white60),
      onPressed: () => ref.read(libraryProvider.notifier).toggleFavorite(songId),
    );
  }
}

// ── Queue view ────────────────────────────────────────────────────────────────

class _QueueView extends ConsumerWidget {
  const _QueueView({required this.state});
  final PlayerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Text('Danh sách phát',
              style: TextStyle(color: Colors.white, fontSize: 18,
                  fontWeight: FontWeight.bold)),
        ),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: state.queue.length,
            // onReorderItem đã trừ 1 khi kéo xuống nên newIndex là chỉ số cuối cùng.
            onReorderItem: (oldIndex, newIndex) => ref
                .read(playerProvider.notifier)
                .moveQueueItem(oldIndex, newIndex),
            itemBuilder: (ctx, i) {
              final song = state.queue[i];
              final isCurrent = i == state.currentIndex;
              return ListTile(
                key: ValueKey(song.filePath),
                trailing: ReorderableDragStartListener(
                  index: i,
                  child: const Icon(Icons.drag_handle, color: Colors.white38),
                ),
                leading: isCurrent
                    ? const Icon(Icons.equalizer, color: Color(0xFF1DB954))
                    : Text('${i + 1}',
                        style: const TextStyle(color: Colors.white38, fontSize: 14)),
                title: Text(song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: isCurrent ? const Color(0xFF1DB954) : Colors.white,
                        fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                        fontSize: 14)),
                subtitle: Text(song.artist,
                    maxLines: 1,
                    style: const TextStyle(color: Colors.white54, fontSize: 12)),
                onTap: () => ref.read(playerProvider.notifier).skipToIndex(i),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ── Album art ─────────────────────────────────────────────────────────────────

class _AlbumArt extends StatelessWidget {
  const _AlbumArt({this.artPath, required this.isPlaying});
  final String? artPath;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    Widget art;
    if (artPath != null) {
      art = Image.file(
        File(artPath!),
        fit: BoxFit.cover,
        cacheWidth: 800,
        errorBuilder: (_, __, ___) => const _ArtPlaceholder(),
      );
    } else {
      art = const _ArtPlaceholder();
    }

    return AnimatedScale(
      scale: isPlaying ? 1.0 : 0.88,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: Container(
        width: double.infinity,
        height: 260,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.5),
                blurRadius: 30, offset: const Offset(0, 15)),
          ],
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(16), child: art),
      ),
    );
  }
}

// ── Seek bar ──────────────────────────────────────────────────────────────────

class _SeekBar extends ConsumerStatefulWidget {
  const _SeekBar();

  @override
  ConsumerState<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends ConsumerState<_SeekBar> {
  double? _dragging;

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final duration = ref.watch(playerProvider.select((s) => s.duration));
    final position = ref.watch(playerPositionProvider).valueOrNull ?? Duration.zero;
    final total = duration.inMilliseconds.toDouble().clamp(1.0, double.infinity);
    final pos = (_dragging ?? position.inMilliseconds.toDouble()).clamp(0.0, total);

    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            activeTrackColor: const Color(0xFF1DB954),
            inactiveTrackColor: Colors.white24,
            thumbColor: Colors.white,
            overlayColor: Colors.white24,
          ),
          child: Slider(
            value: pos,
            min: 0,
            max: total,
            onChanged: (v) => setState(() => _dragging = v),
            onChangeEnd: (v) {
              ref.read(playerProvider.notifier).seek(Duration(milliseconds: v.toInt()));
              setState(() => _dragging = null);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_fmt(Duration(milliseconds: pos.toInt())),
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
              Text(_fmt(duration),
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Controls ──────────────────────────────────────────────────────────────────

class _Controls extends ConsumerWidget {
  const _Controls({required this.state});
  final PlayerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.read(playerProvider.notifier);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _mainRow(n),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              tooltip: 'Lùi 10 giây',
              icon: const Icon(Icons.replay_10, color: Colors.white70, size: 30),
              onPressed: () => n.seekBy(const Duration(seconds: -10)),
            ),
            TextButton(
              onPressed: () => _showSpeedSheet(context, ref),
              child: Text(speedLabel(state.speed),
                  style: TextStyle(
                      color: state.speed == 1.0 ? Colors.white70 : const Color(0xFF1DB954),
                      fontWeight: FontWeight.bold)),
            ),
            IconButton(
              tooltip: 'Tiến 10 giây',
              icon: const Icon(Icons.forward_10, color: Colors.white70, size: 30),
              onPressed: () => n.seekBy(const Duration(seconds: 10)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _mainRow(PlayerNotifier n) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          icon: Icon(Icons.shuffle,
              color: state.shuffle ? const Color(0xFF1DB954) : Colors.white54),
          onPressed: n.toggleShuffle,
        ),
        IconButton(
          icon: const Icon(Icons.skip_previous, color: Colors.white, size: 36),
          onPressed: n.previous,
        ),
        GestureDetector(
          onTap: n.togglePlay,
          child: Container(
            width: 68, height: 68,
            decoration: const BoxDecoration(
                shape: BoxShape.circle, color: Color(0xFF1DB954)),
            child: Icon(state.isPlaying ? Icons.pause : Icons.play_arrow,
                color: Colors.white, size: 38),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.skip_next, color: Colors.white, size: 36),
          onPressed: n.next,
        ),
        IconButton(
          icon: Icon(
            state.repeatMode == AudioServiceRepeatMode.one
                ? Icons.repeat_one
                : Icons.repeat,
            color: state.repeatMode != AudioServiceRepeatMode.none
                ? const Color(0xFF1DB954)
                : Colors.white54,
          ),
          onPressed: n.cycleRepeat,
        ),
      ],
    );
  }
}

void _showSpeedSheet(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF282828),
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final current = ref.watch(playerProvider.select((s) => s.speed));
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Tốc độ phát',
                    style: TextStyle(
                        color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              for (final v in playbackSpeeds)
                ListTile(
                  title: Text(v == 1.0 ? '1.0x (bình thường)' : speedLabel(v),
                      style: TextStyle(
                          color: v == current ? const Color(0xFF1DB954) : Colors.white)),
                  trailing: v == current
                      ? const Icon(Icons.check, color: Color(0xFF1DB954))
                      : null,
                  onTap: () {
                    ref.read(playerProvider.notifier).setSpeed(v);
                    Navigator.of(ctx).pop();
                  },
                ),
            ],
          ),
        );
      },
    ),
  );
}

class _ArtPlaceholder extends StatelessWidget {
  const _ArtPlaceholder();

  @override
  Widget build(BuildContext context) => Container(
        color: const Color(0xFF2A2A2A),
        child: const Icon(Icons.music_note, color: Colors.white24, size: 80),
      );
}
