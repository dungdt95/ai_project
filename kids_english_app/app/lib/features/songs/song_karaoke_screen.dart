import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/fit_content.dart';
import '../../core/media.dart';
import '../../data/languages.dart';
import '../../data/models.dart';

class SongKaraokeScreen extends ConsumerStatefulWidget {
  const SongKaraokeScreen({super.key, required this.song, required this.baseDir});

  final Song song;
  final String? baseDir;

  @override
  ConsumerState<SongKaraokeScreen> createState() => _SongKaraokeScreenState();
}

class _SongKaraokeScreenState extends ConsumerState<SongKaraokeScreen> {
  int _currentSeconds = 0;
  double _currentPosSec = 0.0;
  int _activeIndex = -1;
  bool _isPlaying = false;

  /// Ngôn ngữ chốt một lần khi mở bài hát.
  late final LanguageConfig _lang = ref.read(activeLanguageConfigProvider);

  final ScrollController _scrollController = ScrollController();

  /// Khoá theo từng dòng lời để cuộn đúng vị trí thật (dòng có thể cao khác nhau khi xuống hàng / có phiên âm).
  late final List<GlobalKey> _lineKeys = List.generate(widget.song.lyrics.length, (_) => GlobalKey());
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<PlayerState>? _stateSub;
  Timer? _fallbackTimer;

  @override
  void initState() {
    super.initState();
    _startSong();
  }

  void _startSong() {
    _isPlaying = true;
    _currentSeconds = 0;
    _currentPosSec = 0.0;
    _activeIndex = -1;
    _posSub?.cancel();
    _stateSub?.cancel();
    _fallbackTimer?.cancel();

    final audio = ref.read(audioProvider);
    final lyricsText = widget.song.lyrics.map((l) => l.text).join(" ");
    audio.play(widget.song.audio, lyricsText, baseDir: widget.baseDir);

    // Lắng nghe vị trí phát nhạc theo thời gian thực (độ chính xác mili-giây)
    _posSub = audio.positionStream.listen((pos) {
      if (!mounted) return;
      _fallbackTimer?.cancel();
      final posSec = pos.inMilliseconds / 1000.0;
      _updatePosition(posSec);
    });

    _stateSub = audio.playerStateStream.listen((state) {
      if (!mounted) return;
      print('>>> [Karaoke] Audio player state: ${state.processingState}, playing: ${state.playing}');
      if (state.processingState == ProcessingState.completed) {
        setState(() {
          _isPlaying = false;
        });
      }
    });

    // Fallback timer (chỉ chạy nếu positionStream không phát tín hiệu sau 2 giây)
    _fallbackTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted || !_isPlaying) return;
      print('>>> [Karaoke] WARNING: positionStream not received, using fallback timer');
      _fallbackTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_isPlaying) return;
        if (_currentSeconds < 45) {
          _updatePosition((_currentSeconds + 1).toDouble());
        } else {
          _fallbackTimer?.cancel();
          setState(() => _isPlaying = false);
        }
      });
    });
  }

  void _updatePosition(double posSec) {
    final sec = posSec.floor();
    int idx = -1;
    for (var i = 0; i < widget.song.lyrics.length; i++) {
      if (posSec >= widget.song.lyrics[i].t.toDouble()) {
        idx = i;
      }
    }

    if (idx != _activeIndex || sec != _currentSeconds) {
      final prevIdx = _activeIndex;
      setState(() {
        _currentSeconds = sec;
        _currentPosSec = posSec;
        _activeIndex = idx;
      });

      // Tự động cuộn danh sách lời bài hát đưa câu đang hát ra giữa màn hình
      if (idx != prevIdx && idx >= 0 && idx < _lineKeys.length) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToLine(idx));
        // Dòng đang hát phóng to chữ trong 300ms (có thể cao thêm) → căn lại một lần sau khi phóng xong.
        Future.delayed(const Duration(milliseconds: 380), () => _scrollToLine(idx));
      }
    } else {
      _currentPosSec = posSec;
    }
  }

  /// Cuộn khung lời để câu [idx] nằm phía trên giữa khung (còn thấy câu kế tiếp).
  void _scrollToLine(int idx) {
    if (!mounted || idx != _activeIndex) return;
    final ctx = _lineKeys[idx].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.3,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  void _replay() {
    _startSong();
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _stateSub?.cancel();
    _fallbackTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final firstT = widget.song.lyrics.isNotEmpty ? widget.song.lyrics.first.t.toDouble() : 3.0;
    final isIntro = _activeIndex < 0 && _currentPosSec < firstT;

    // Co giãn theo màn hình: thiết kế gốc cho máy tính bảng (~1000×520). Điện thoại nhỏ để ngang
    // thu nhỏ chữ/bìa và nhường thêm bề ngang cho khung lời để câu hát ít xuống dòng.
    final screen = MediaQuery.sizeOf(context);
    final s = math.min(screen.width / 1000, screen.height / 520).clamp(0.55, 1.0);
    final compact = screen.width < 820;
    final currentFont = math.max(17.0, 28 * s);
    final otherFont = math.max(14.0, 20 * s);

    return Scaffold(
      backgroundColor: AppColors.sky,
      body: SafeArea(
        child: Stack(
          children: [
            // Nút Back
            Positioned(
              left: 16,
              top: 12,
              child: IconButton.filled(
                iconSize: 32,
                style: IconButton.styleFrom(backgroundColor: Colors.white70),
                icon: const Icon(Icons.arrow_back_rounded, color: AppColors.ink),
                onPressed: () {
                  ref.read(audioProvider).stop();
                  context.pop();
                },
              ),
            ),

            // Tiêu đề bài hát
            // Tên bài: luôn một dòng, tự co khi màn hẹp (không xuống dòng đè lên khung lời).
            Positioned(
              top: 14,
              left: 80,
              right: 80,
              height: 44,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.song.title,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: AppColors.ink,
                      locale: _lang.locale,
                    ),
                  ),
                ),
              ),
            ),

            // Khu vực trình bày: Bìa bài hát (Trái) + Lời Karaoke chạy (Phải)
            Positioned.fill(
              top: 64,
              bottom: compact ? 10 : 20,
              left: compact ? 16 : 32,
              right: compact ? 16 : 32,
              child: Row(
                children: [
                  // Bìa bài hát + linh vật nhảy theo nhạc (tự thu nhỏ cho vừa chiều cao, nút Replay luôn hiện)
                  Expanded(
                    flex: compact ? 3 : 4,
                    child: FitContent(
                      padding: EdgeInsets.zero,
                      designWidth: 220, // đủ chỗ cho nút Replay rồi thu nhỏ cho vừa cột
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                                width: 200,
                                height: 200,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(32),
                                  boxShadow: const [
                                    BoxShadow(color: Colors.black12, blurRadius: 16, offset: Offset(0, 6)),
                                  ],
                                ),
                                padding: const EdgeInsets.all(12),
                                child: MediaImage(widget.song.cover, baseDir: widget.baseDir, label: widget.song.title),
                              )
                              .animate(target: _isPlaying ? 1 : 0)
                              .shake(duration: 2.seconds, hz: 1, curve: Curves.easeInOut),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.orange,
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                ),
                                onPressed: _replay,
                                icon: const Icon(Icons.replay_rounded, size: 28),
                                label: Text(
                                  _lang.prompts.replayButton,
                                  style: TextStyle(fontSize: 20, locale: _lang.locale),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Danh sách lời bài hát Karaoke
                  SizedBox(width: compact ? 10 : 0),
                  Expanded(
                    flex: compact ? 7 : 6,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 24 * s, vertical: 16 * s),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 12, offset: Offset(0, 4))],
                      ),
                      child: Column(
                        children: [
                          if (isIntro)
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: AppColors.orange.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('🎶 ', style: TextStyle(fontSize: 20)),
                                  Flexible(
                                    child: Text(
                                      _lang.prompts.introCountdown((firstT - _currentPosSec).ceil().clamp(1, 15)),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.orange,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ).animate().scale(duration: 300.ms),
                          Expanded(
                            // Bài hát chỉ ~8–12 dòng: dựng sẵn mọi dòng để cuộn đúng tới dòng đang hát.
                            child: SingleChildScrollView(
                              key: const Key('karaoke_lyrics'),
                              controller: _scrollController,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = 0; i < widget.song.lyrics.length; i++)
                                    _lyricLine(i, currentFont, otherFont, s),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lyricLine(int i, double currentFont, double otherFont, double s) {
    final line = widget.song.lyrics[i];
    final isCurrent = i == _activeIndex;
    final isPast = i < _activeIndex;
    return KeyedSubtree(
      key: _lineKeys[i],
      child: Builder(
        builder: (context) {
          return Padding(
            padding: EdgeInsets.symmetric(vertical: 8 * s),
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 300),
              style: TextStyle(
                fontSize: isCurrent ? currentFont : otherFont,
                fontWeight: isCurrent ? FontWeight.w900 : FontWeight.w600,
                color: isCurrent ? AppColors.orange : (isPast ? Colors.grey.shade600 : Colors.grey.shade400),
                locale: _lang.locale,
              ),
              child: Row(
                children: [
                  if (isCurrent)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text('🎵', style: TextStyle(fontSize: 24 * s)),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(line.text),
                        if (_lang.showReading && (line.reading ?? '').isNotEmpty)
                          Text(
                            line.reading!,
                            key: const Key('lyric_reading'),
                            style: TextStyle(
                              fontSize: math.max(11.0, 14 * s),
                              fontWeight: FontWeight.w500,
                              color: Colors.grey.shade500,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
