import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/player_provider.dart';
import '../../../core/platform/screen_wakelock.dart';
import '../../library/domain/song.dart';
import '../domain/lrc_parser.dart';
import '../domain/lyrics_data.dart';
import 'lyrics_provider.dart';

/// Màn hình Bắt nhịp tay (Tap-to-Sync): phát bài hát và chạm nút mỗi khi ca sĩ
/// bắt đầu hát câu hiện tại để tự tạo file `.lrc` khớp 100% với đúng bản thu.
class TapSyncScreen extends ConsumerStatefulWidget {
  const TapSyncScreen({
    super.key,
    required this.song,
    required this.lines,
  });

  final Song song;
  final List<String> lines;

  @override
  ConsumerState<TapSyncScreen> createState() => _TapSyncScreenState();
}

class _TapSyncScreenState extends ConsumerState<TapSyncScreen> {
  late final List<Duration?> _stamps;
  late final List<GlobalKey> _itemKeys;
  int _cursor = 0;

  @override
  void initState() {
    super.initState();
    ScreenWakelock.acquire();
    _stamps = List<Duration?>.filled(widget.lines.length, null);
    _itemKeys = List.generate(widget.lines.length, (_) => GlobalKey());
  }

  @override
  void dispose() {
    ScreenWakelock.release();
    super.dispose();
  }

  bool get _isFinished => _cursor >= widget.lines.length;
  int get _stampedCount => _stamps.where((d) => d != null).length;

  void _stampCurrent() {
    if (_isFinished) return;
    final pos = ref.read(audioHandlerProvider).position;
    setState(() {
      _stamps[_cursor] = pos;
      _cursor++;
    });
    _scrollToCursor();
  }

  void _undoOne() {
    if (_cursor <= 0) return;
    setState(() {
      _cursor--;
      _stamps[_cursor] = null;
    });
    _scrollToCursor();
  }

  void _scrollToCursor() {
    final target = _cursor.clamp(0, widget.lines.length - 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _itemKeys[target].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.35,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _rewind3s() async {
    final handler = ref.read(audioHandlerProvider);
    final next = handler.position - const Duration(seconds: 3);
    await handler.seek(next.isNegative ? Duration.zero : next);
  }

  Future<void> _restartSong() async {
    final handler = ref.read(audioHandlerProvider);
    await handler.seek(Duration.zero);
    if (!handler.playing) {
      ref.read(playerProvider.notifier).togglePlay();
    }
  }

  Future<void> _save() async {
    final synced = <LyricLine>[];
    for (var i = 0; i < widget.lines.length; i++) {
      synced.add(LyricLine(text: widget.lines[i], time: _stamps[i]));
    }
    final raw = formatLrc(synced);
    await ref.read(lyricsProvider.notifier).save(
          widget.song.id,
          LyricsEntry(
            raw: raw,
            offsetMs: 0,
            useSynced: true,
            source: 'tap_sync',
          ),
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu lời Karaoke khớp nhịp!')),
      );
      Navigator.of(context).pop(true);
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final ds = ((d.inMilliseconds % 1000) ~/ 100).toString();
    return '$m:$s.$ds';
  }

  @override
  Widget build(BuildContext context) {
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final pos = ref.watch(playerPositionProvider).valueOrNull ?? Duration.zero;

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Bắt nhịp tay', style: TextStyle(fontSize: 16)),
            Text(
              '$_stampedCount / ${widget.lines.length} câu · ${widget.song.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _stampedCount > 0 ? _save : null,
            child: Text(
              'Lưu',
              style: TextStyle(
                color: _stampedCount > 0
                    ? const Color(0xFF1DB954)
                    : Colors.white24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: const Color(0xFF1C1C1C),
            child: const Text(
              'Bấm phát nhạc từ đầu, đến khi ca sĩ vừa hát câu được tô sáng thì chạm nút xanh bên dưới.',
              style: TextStyle(color: Colors.white60, fontSize: 12),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
              itemCount: widget.lines.length,
              itemBuilder: (ctx, i) {
                final isCurrent = i == _cursor;
                final stamp = _stamps[i];
                return Container(
                  key: _itemKeys[i],
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isCurrent
                        ? const Color(0xFF1DB954).withValues(alpha: 0.16)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: isCurrent
                        ? Border.all(
                            color: const Color(0xFF1DB954), width: 1.5)
                        : null,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 56,
                        child: Text(
                          stamp != null ? _fmt(stamp) : '--:--.-',
                          style: TextStyle(
                            fontSize: 11,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: stamp != null
                                ? const Color(0xFF1DB954)
                                : Colors.white24,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          widget.lines[i],
                          style: TextStyle(
                            fontSize: isCurrent ? 17 : 14,
                            fontWeight: isCurrent
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isCurrent
                                ? Colors.white
                                : stamp != null
                                    ? Colors.white38
                                    : Colors.white70,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            decoration: const BoxDecoration(
              color: Color(0xFF1A1A1A),
              border: Border(top: BorderSide(color: Colors.white12)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'Phát từ đầu',
                        icon: const Icon(Icons.replay, color: Colors.white70),
                        onPressed: _restartSong,
                      ),
                      IconButton(
                        tooltip: 'Tua lùi 3 giây',
                        icon: const Icon(Icons.replay_5, color: Colors.white70),
                        onPressed: _rewind3s,
                      ),
                      IconButton(
                        icon: Icon(
                          isPlaying
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_filled,
                          color: Colors.white,
                          size: 40,
                        ),
                        onPressed: () =>
                            ref.read(playerProvider.notifier).togglePlay(),
                      ),
                      Text(
                        _fmt(pos),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Quay lại 1 câu',
                        icon: Icon(
                          Icons.undo,
                          color: _cursor > 0 ? Colors.amber : Colors.white24,
                        ),
                        onPressed: _cursor > 0 ? _undoOne : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: _isFinished ? _save : _stampCurrent,
                      icon: Icon(
                        _isFinished ? Icons.check : Icons.touch_app,
                        size: 24,
                      ),
                      label: Text(
                        _isFinished
                            ? 'HOÀN TẤT & LƯU KARAOKE'
                            : 'CHẠM KHI VÀO CÂU NÀY',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.4,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1DB954),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
