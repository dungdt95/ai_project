import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/ai/ai_provider.dart';
import '../../../core/ai/gemini_client.dart';
import '../../../core/audio/player_provider.dart';
import '../../../core/platform/screen_wakelock.dart';
import '../../library/domain/song.dart';
import '../../library/domain/title_cleaner.dart';
import '../../settings/presentation/settings_screen.dart';
import '../data/ai_lyrics_service.dart';
import '../data/lyrics_repo.dart';
import '../domain/lrc_parser.dart';
import '../domain/lyrics_data.dart';
import '../domain/lyrics_lint.dart';
import '../domain/lyrics_reference_check.dart';
import '../domain/lyrics_verify_plan.dart';
import 'lyrics_editor_screen.dart';
import 'lyrics_provider.dart';
import 'tap_sync_screen.dart';

/// Màn hình hiển thị lời bài hát (Karaoke chạy chữ theo nhịp hoặc Lời thường)
/// nhúng trực tiếp trong `NowPlayingScreen`.
class LyricsView extends ConsumerStatefulWidget {
  const LyricsView({super.key, required this.song});

  final Song song;

  @override
  ConsumerState<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends ConsumerState<LyricsView> {
  List<GlobalKey> _lineKeys = const [];
  String? _lastKeySignature;
  int _lastScrolledIdx = -1;
  bool _aiGenerating = false;
  String _aiStage = '';

  @override
  void initState() {
    super.initState();
    ScreenWakelock.acquire();
  }

  @override
  void dispose() {
    ScreenWakelock.release();
    super.dispose();
  }

  Future<void> _generateWithAi(String? referenceLyrics) async {
    if (_aiGenerating) return;
    final settings = ref.read(aiSettingsProvider);
    if (!settings.hasApiKey) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Chưa có Gemini API Key. Hãy nhập key trong Cài đặt.')),
      );
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SettingsScreen()),
      );
      return;
    }

    final chunked = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: const Text('Chọn chế độ AI Karaoke'),
        content: const Text(
          '• Chính xác (Cắt khúc 60s – Khuyên dùng): Cắt nhạc thành từng đoạn 60 giây rồi ghép lại. Khớp đều từ đầu đến cuối & đủ 100% lời (tốn ~4 lượt API).\n\n'
          '• Nhanh (1 lượt API): Gửi cả bài 1 lần, tiết kiệm lượt gọi.',
          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Huỷ', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Nhanh (1 lượt)',
                style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Chính xác (Cắt 60s)',
                style: TextStyle(
                    color: Color(0xFF1DB954), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (chunked == null || !mounted) return;

    setState(() {
      _aiGenerating = true;
      _aiStage = chunked
          ? 'Đang chuẩn bị cắt nhạc thành từng đoạn 60 giây...'
          : 'Đang chuẩn bị gửi file nhạc cho Gemini AI...';
    });
    try {
      final service = AiLyricsService(ref.read(geminiClientProvider));
      final generated = await service.generateKaraokeLyrics(
        settings: settings,
        song: widget.song,
        referenceLyrics: referenceLyrics,
        actualDurationMs: _effectiveDurationMs(),
        chunkedMode: chunked,
        onStage: (stage) {
          if (mounted) setState(() => _aiStage = stage);
        },
      );
      await ref
          .read(lyricsProvider.notifier)
          .save(widget.song.id, generated.entry);
      if (mounted) {
        final base = chunked
            ? 'AI đã tạo xong lời Karaoke (chế độ cắt khúc 60s)!'
            : 'AI đã tạo xong lời Karaoke!';
        final note = generated.reviewFailed
            ? ' Chưa rà soát lần cuối được.'
            : generated.remaining.isNotEmpty
                ? ' Đã rà soát, còn ${generated.remaining.length} chỗ cần kiểm tra.'
                : '';
        final ref = generated.reference;
        final verify = generated.verify;
        final refNote = ref == null
            ? ''
            : [
                if (ref.addedWordCount > 0)
                  ' Đối chiếu LRC: bổ sung ${ref.addedWordCount} từ.',
                // Đã nghe lại thì chỉ còn báo chỗ chưa xác nhận được.
                if (verify == null && ref.missing.isNotEmpty)
                  ' ${ref.missing.length} câu LRC có thể bị thiếu.',
                if (verify != null) ..._verifyNotes(verify),
              ].join();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$base$note$refNote')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyAiError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _aiGenerating = false);
    }
  }

  Future<void> _proofreadWithAi(LyricsEntry currentEntry) async {
    if (_aiGenerating) return;
    final settings = ref.read(aiSettingsProvider);
    if (!settings.hasApiKey) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Chưa có Gemini API Key. Hãy nhập key trong Cài đặt.')),
      );
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SettingsScreen()),
      );
      return;
    }

    // Cho người dùng chọn đúng bản LRCLIB làm nguồn chữ chuẩn (có thể sửa từ khoá nếu cắt tên sai).
    final chosen = await showModalBottomSheet<LrcLibCandidate>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _LrcSearchSheet(
        song: widget.song,
        heading: 'Chọn bản lời chuẩn (LRCLIB) để đối chiếu chính tả',
      ),
    );
    if (chosen == null || !mounted) return;
    final refText = chosen.hasPlain ? chosen.plainLyrics! : chosen.syncedLyrics!;

    setState(() {
      _aiGenerating = true;
      _aiStage = 'AI đang ghép chữ chuẩn từ "${chosen.trackName}"...';
    });
    try {
      final service = AiLyricsService(
        ref.read(geminiClientProvider),
        lyricsRepo: ref.read(lyricsRepoProvider),
      );
      final result = await service.proofreadLyricsWithLrcLib(
        settings: settings,
        song: widget.song,
        currentEntry: currentEntry,
        referenceLyrics: refText,
        actualDurationMs: _effectiveDurationMs(),
        onStage: (stage) {
          if (mounted) setState(() => _aiStage = stage);
        },
      );
      if (!mounted) return;
      // Câu LRC nghi thiếu/không tìm thấy cũng phải được xem, kể cả khi không sửa chữ nào.
      final verify = result.verify;
      final refIssues = (result.reference?.missing
                  .where((m) => !(verify?.coveredRefIndexes.contains(m.refIndex) ?? false))
                  .length ??
              0) +
          (result.reference?.unmatchedRefLines.length ?? 0) +
          (verify?.unresolved.length ?? 0);
      if (result.changedLines == 0 &&
          result.remaining.isEmpty &&
          !result.reviewFailed &&
          refIssues == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Lời đã khớp bản chuẩn, không cần sửa')),
        );
        return;
      }
      final apply = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF1E1E1E),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        builder: (_) => _ProofreadPreviewSheet(result: result),
      );
      if (apply != true || !mounted) return;
      await ref.read(lyricsProvider.notifier).save(widget.song.id, result.entry);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã áp dụng ${result.changedLines} câu sửa chính tả.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyAiError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _aiGenerating = false);
    }
  }

  void _ensureKeys(String signature, int count) {
    if (_lastKeySignature == signature && _lineKeys.length == count) return;
    _lastKeySignature = signature;
    _lineKeys = List.generate(count, (_) => GlobalKey());
    _lastScrolledIdx = -1;
  }

  Future<void> _openLrcSearch() async {
    final chosen = await showModalBottomSheet<LrcLibCandidate>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _LrcSearchSheet(song: widget.song),
    );
    if (chosen == null || !mounted) return;

    final songDurMs = _effectiveDurationMs();
    final mismatch = isDurationMismatch(songDurMs, chosen.durationSec);
    final raw = chosen.hasSynced ? chosen.syncedLyrics! : chosen.plainLyrics!;
    // Nếu thời lượng lệch > 5s, mặc định mở ở chế độ Lời thường để tránh chạy sai nhịp;
    // người dùng vẫn có thể bật Karaoke, chỉnh offset hoặc Bắt nhịp tay bất cứ lúc nào.
    final entry = LyricsEntry(
      raw: raw,
      offsetMs: 0,
      useSynced: chosen.hasSynced && !mismatch,
      source: 'lrclib',
      lrcDurationSec: chosen.durationSec,
    );
    await ref.read(lyricsProvider.notifier).save(widget.song.id, entry);
  }

  Future<void> _openManualEditor([String initial = '']) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => LyricsEditorScreen(
        song: widget.song,
        initialRaw: initial,
      ),
    ));
  }

  Future<void> _openTapSync(String raw) async {
    final plain = extractPlainLines(raw);
    if (plain.isEmpty) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TapSyncScreen(song: widget.song, lines: plain),
    ));
  }

  int _effectiveDurationMs() {
    final playerDur = ref.read(playerProvider).duration.inMilliseconds;
    return playerDur > 0 ? playerDur : widget.song.durationMs;
  }

  @override
  Widget build(BuildContext context) {
    final entry = ref.watch(lyricsProvider.select((m) => m[widget.song.id]));

    if (_aiGenerating) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Color(0xFF1DB954)),
              const SizedBox(height: 16),
              Text(
                _aiStage,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
              const SizedBox(height: 8),
              const Text(
                'Quá trình này có thể mất 15–30 giây tùy độ dài bài hát.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    if (entry == null) {
      return _EmptyLyrics(
        onSearchOnline: _openLrcSearch,
        onGenerateAi: () => _generateWithAi(null),
        onManualPaste: () => _openManualEditor(),
      );
    }

    final parsed = parseLrc(entry.raw);
    final karaokeMode = parsed.hasTimestamps && entry.useSynced;
    final songDurMs = _effectiveDurationMs();
    final diffSec = entry.source == 'lrclib'
        ? durationDiffSeconds(songDurMs, entry.lrcDurationSec)
        : null;
    final showMismatchBanner = diffSec != null && diffSec > 5;

    return Column(
      children: [
        // ── Thanh công cụ chế độ & chỉnh lệch nhịp ──────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 6),
          child: Row(
            children: [
              if (parsed.hasTimestamps)
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Karaoke')),
                    ButtonSegment(value: false, label: Text('Lời thường')),
                  ],
                  selected: {karaokeMode},
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    textStyle: const WidgetStatePropertyAll(
                        TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    backgroundColor: WidgetStateProperty.resolveWith((states) =>
                        states.contains(WidgetState.selected)
                            ? const Color(0xFF1DB954)
                            : Colors.white10),
                    foregroundColor:
                        const WidgetStatePropertyAll(Colors.white),
                  ),
                  onSelectionChanged: (s) => ref
                      .read(lyricsProvider.notifier)
                      .setUseSynced(widget.song.id, s.first),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white10,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text('Lời thường',
                      style: TextStyle(color: Colors.white70, fontSize: 12)),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Chỉnh sửa câu / Copy-Paste đoạn',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.edit_note, color: Colors.white70),
                onPressed: () => _openManualEditor(entry.raw),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white70),
                color: const Color(0xFF282828),
                onSelected: (v) async {
                  switch (v) {
                    case 'ai':
                      await _generateWithAi(entry.raw);
                    case 'spell':
                      await _proofreadWithAi(entry);
                    case 'tap':
                      await _openTapSync(entry.raw);
                    case 'search':
                      await _openLrcSearch();
                    case 'edit':
                      await _openManualEditor(entry.raw);
                    case 'delete':
                      await ref.read(lyricsProvider.notifier).delete(widget.song.id);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'ai',
                    child: Row(children: [
                      Icon(Icons.auto_awesome, size: 18, color: Color(0xFF1DB954)),
                      SizedBox(width: 8),
                      Text('AI nghe nhạc căn lại Karaoke'),
                    ]),
                  ),
                  PopupMenuItem(
                    value: 'spell',
                    child: Row(children: [
                      Icon(Icons.spellcheck, size: 18, color: Colors.amber),
                      SizedBox(width: 8),
                      Text('Sửa lỗi chính tả (AI + LRCLIB)'),
                    ]),
                  ),
                  PopupMenuItem(
                    value: 'tap',
                    child: Row(children: [
                      Icon(Icons.touch_app, size: 18, color: Color(0xFF1DB954)),
                      SizedBox(width: 8),
                      Text('Bắt nhịp tay (Tap-to-Sync)'),
                    ]),
                  ),
                  PopupMenuItem(
                    value: 'search',
                    child: Row(children: [
                      Icon(Icons.search, size: 18, color: Colors.white70),
                      SizedBox(width: 8),
                      Text('Tìm bản lời khác (LRCLIB)'),
                    ]),
                  ),
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(children: [
                      Icon(Icons.edit_outlined, size: 18, color: Colors.white70),
                      SizedBox(width: 8),
                      Text('Sửa / Dán lời'),
                    ]),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(children: [
                      Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                      SizedBox(width: 8),
                      Text('Xoá lời', style: TextStyle(color: Colors.redAccent)),
                    ]),
                  ),
                ],
              ),
            ],
          ),
        ),

        // ── Thanh chỉnh lệch nhịp riêng (rộng rãi, dễ bấm, có bước 0.5s & 2s) ─
        if (karaokeMode)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: _OffsetControls(
              songId: widget.song.id,
              offsetMs: entry.offsetMs,
            ),
          ),

        // ── Cảnh báo lệch thời lượng (khi bản LRC khác bản thu YouTube) ─────
        if (showMismatchBanner)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: Colors.amber, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Bản lời lệch ${diffSec}s so với nhạc. Dùng Lời thường hoặc Bắt nhịp tay để khớp 100%.',
                    style: const TextStyle(color: Colors.amber, fontSize: 11.5),
                  ),
                ),
                TextButton(
                  onPressed: () => _openTapSync(entry.raw),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Bắt nhịp',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),

        // ── Nội dung lời bài hát ────────────────────────────────────────────
        Expanded(
          child: karaokeMode
              ? _buildKaraokeList(parsed.lines, entry.offsetMs)
              : _buildPlainList(extractPlainLines(entry.raw)),
        ),
      ],
    );
  }

  Widget _buildKaraokeList(List<LyricLine> lines, int offsetMs) {
    _ensureKeys('${widget.song.id}:${lines.length}', lines.length);
    final pos = ref.watch(playerPositionProvider).valueOrNull ?? Duration.zero;
    final activeIdx = activeLineIndex(lines, pos, offsetMs: offsetMs);

    if (activeIdx >= 0 && activeIdx != _lastScrolledIdx) {
      _lastScrolledIdx = activeIdx;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || activeIdx >= _lineKeys.length) return;
        final ctx = _lineKeys[activeIdx].currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.4,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < lines.length; i++)
            GestureDetector(
              key: _lineKeys[i],
              onTap: lines[i].time == null
                  ? null
                  : () {
                      final seekMs = (lines[i].time!.inMilliseconds - offsetMs)
                          .clamp(0, 1 << 30);
                      ref
                          .read(playerProvider.notifier)
                          .seek(Duration(milliseconds: seekMs));
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style: TextStyle(
                    fontSize: i == activeIdx ? 21 : 16,
                    height: 1.4,
                    fontWeight:
                        i == activeIdx ? FontWeight.bold : FontWeight.w500,
                    color: i == activeIdx
                        ? const Color(0xFF1DB954)
                        : (activeIdx >= 0 && i < activeIdx)
                            ? Colors.white38
                            : Colors.white70,
                  ),
                  child: Text(lines[i].text),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPlainList(List<String> lines) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 80),
      itemCount: lines.length,
      itemBuilder: (ctx, i) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Text(
          lines[i],
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            height: 1.5,
          ),
        ),
      ),
    );
  }
}

class _OffsetControls extends ConsumerWidget {
  const _OffsetControls({required this.songId, required this.offsetMs});
  final String songId;
  final int offsetMs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sec = offsetMs / 1000.0;
    final label = sec == 0
        ? 'Nhịp: 0.0s'
        : sec > 0
            ? 'Sớm +${sec.toStringAsFixed(1)}s'
            : 'Chậm ${sec.toStringAsFixed(1)}s';
    final n = ref.read(lyricsProvider.notifier);

    Widget stepBtn(String text, int deltaMs) => InkWell(
          onTap: () => n.adjustOffset(songId, deltaMs),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              text,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              stepBtn('-2s', -2000),
              const SizedBox(width: 6),
              stepBtn('-0.5s', -500),
            ],
          ),
          GestureDetector(
            onTap: offsetMs != 0 ? () => n.resetOffset(songId) : null,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: offsetMs != 0 ? const Color(0xFF1DB954) : Colors.white60,
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              stepBtn('+0.5s', 500),
              const SizedBox(width: 6),
              stepBtn('+2s', 2000),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyLyrics extends StatelessWidget {
  const _EmptyLyrics({
    required this.onSearchOnline,
    required this.onGenerateAi,
    required this.onManualPaste,
  });

  final VoidCallback onSearchOnline;
  final VoidCallback onGenerateAi;
  final VoidCallback onManualPaste;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lyrics_outlined, size: 64, color: Colors.white24),
            const SizedBox(height: 16),
            const Text('Chưa có lời cho bài hát này',
                style: TextStyle(color: Colors.white70, fontSize: 16)),
            const SizedBox(height: 8),
            const Text(
              'Tìm từ kho LRCLIB, để AI nghe trực tiếp file nhạc tạo Karaoke, hoặc tự dán lời.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white38, fontSize: 13),
            ),
            const SizedBox(height: 22),
            ElevatedButton.icon(
              onPressed: onSearchOnline,
              icon: const Icon(Icons.search),
              label: const Text('Tìm lời online (LRCLIB)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1DB954),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onGenerateAi,
              icon: const Icon(Icons.auto_awesome,
                  size: 18, color: Color(0xFF1DB954)),
              label: const Text('AI nghe nhạc tạo Karaoke'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white24),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onManualPaste,
              icon: const Icon(Icons.paste, color: Colors.white70, size: 18),
              label: const Text('Dán / Nhập lời thủ công',
                  style: TextStyle(color: Colors.white70)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── BottomSheet tìm lời trên LRCLIB ───────────────────────────────────────────

class _LrcSearchSheet extends ConsumerStatefulWidget {
  const _LrcSearchSheet({required this.song, this.heading});
  final Song song;
  final String? heading;

  @override
  ConsumerState<_LrcSearchSheet> createState() => _LrcSearchSheetState();
}

class _LrcSearchSheetState extends ConsumerState<_LrcSearchSheet> {
  late final TextEditingController _ctrl;
  List<LrcLibCandidate> _results = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final cleaned = cleanYoutubeTitle(widget.song.title, widget.song.artist);
    _ctrl = TextEditingController(text: cleaned.title);
    _search();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search([String? custom]) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref.read(lyricsRepoProvider).searchLrcLib(
            title: widget.song.title,
            artist: widget.song.artist,
            songDurationMs: widget.song.durationMs,
            customQuery: custom,
          );
      if (!mounted) return;
      setState(() {
        _results = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Không kết nối được tới LRCLIB. Kiểm tra mạng và thử lại.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final songDurMs = ref.read(playerProvider).duration.inMilliseconds > 0
        ? ref.read(playerProvider).duration.inMilliseconds
        : widget.song.durationMs;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          if (widget.heading != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                widget.heading!,
                style: const TextStyle(
                    color: Colors.amber,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              controller: _ctrl,
              style: const TextStyle(color: Colors.white),
              textInputAction: TextInputAction.search,
              onSubmitted: (q) => _search(q),
              decoration: InputDecoration(
                hintText: 'Tên bài hát cần tìm lời...',
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(Icons.search, color: Colors.white38),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.send, color: Color(0xFF1DB954)),
                  onPressed: () => _search(_ctrl.text),
                ),
                filled: true,
                fillColor: const Color(0xFF282828),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF1DB954)))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.redAccent)),
                        ),
                      )
                    : _results.isEmpty
                        ? const Center(
                            child: Text(
                              'Không tìm thấy lời trên LRCLIB.\nHãy thử rút gọn tên bài hát hoặc dán lời thủ công.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white54),
                            ),
                          )
                        : ListView.separated(
                            controller: scrollCtrl,
                            itemCount: _results.length,
                            separatorBuilder: (_, __) =>
                                const Divider(color: Colors.white10, height: 1),
                            itemBuilder: (_, i) {
                              final c = _results[i];
                              final diff =
                                  durationDiffSeconds(songDurMs, c.durationSec);
                              final matchGood = diff != null && diff <= 5;
                              return ListTile(
                                title: Text(
                                  c.trackName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 14),
                                ),
                                subtitle: Text(
                                  '${c.artistName.isEmpty ? 'Không rõ nghệ sĩ' : c.artistName}'
                                  '${c.durationLabel.isNotEmpty ? ' · ${c.durationLabel}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white54, fontSize: 12),
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    _Badge(
                                      text:
                                          c.hasSynced ? 'Karaoke' : 'Lời thường',
                                      color: c.hasSynced
                                          ? const Color(0xFF1DB954)
                                          : Colors.white38,
                                    ),
                                    if (diff != null) ...[
                                      const SizedBox(height: 4),
                                      _Badge(
                                        text: matchGood
                                            ? 'Khớp nhịp'
                                            : 'Lệch ${diff}s',
                                        color: matchGood
                                            ? const Color(0xFF1DB954)
                                            : Colors.amber,
                                      ),
                                    ],
                                  ],
                                ),
                                onTap: () => Navigator.of(ctx).pop(c),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 10, fontWeight: FontWeight.w600)),
      );
}

List<String> _verifyNotes(VerifyOutcome v) => [
      if (v.insertedCount > 0) ' Nghe lại: chèn ${v.insertedCount} câu.',
      if (v.removedWords > 0) ' Bỏ ${v.removedWords} từ bổ sung sai.',
      if (v.unresolved.isNotEmpty)
        ' ${v.unresolved.length} chỗ chưa xác nhận được.',
    ];

/// Xem trước các câu sẽ đổi khi sửa chính tả; trả `true` khi người dùng bấm "Áp dụng".
class _ProofreadPreviewSheet extends StatelessWidget {
  const _ProofreadPreviewSheet({required this.result});

  final ProofreadResult result;

  static const _maxShown = 50;

  @override
  Widget build(BuildContext context) {
    final shown = result.changes.take(_maxShown).toList();
    final extra = result.changes.length - shown.length;
    final notes = <String>[
      'Sửa ${result.changedLines} câu',
      if (result.protectedWords > 0)
        'giữ ${result.protectedWords} chỗ theo giọng hát',
      if (result.revertedLines > 0)
        '${result.revertedLines} câu AI lệch nên giữ nguyên',
    ];
    final reviewNote = result.reviewFailed
        ? 'Rà soát lần cuối: chưa thực hiện được'
        : 'Rà soát lần cuối: sửa thêm ${result.reviewFixed} chỗ';
    final ref = result.reference;
    final refNote = ref == null
        ? 'Đối chiếu LRC: không có bản LRC để đối chiếu'
        : 'Đối chiếu LRC: bổ sung ${ref.addedWordCount} từ';
    final verify = result.verify;
    final verifyNote = verify == null
        ? null
        : 'Nghe lại xác nhận: chèn ${verify.insertedCount} câu, '
            'giữ ${verify.keptWords} từ bổ sung, bỏ ${verify.removedWords} từ'
            '${verify.failedListens > 0 ? ' (${verify.failedListens} lượt nghe lỗi)' : ''}';
    final canApply = result.changedLines > 0;
    final addedByAfter = <String, ReferenceAddition>{
      if (ref != null)
        for (final a in ref.additions) a.after: a,
    };
    // Câu LRC nghi thiếu đã đưa ra nghe được báo riêng (đã chèn / không hát / chưa xác nhận).
    final missing = ref == null
        ? const <MissingRefLine>[]
        : [
            for (final m in ref.missing)
              if (!(verify?.coveredRefIndexes.contains(m.refIndex) ?? false)) m,
          ];
    // Các mục cuối danh sách: câu chèn, cần kiểm tra lại, chưa xác nhận, câu LRC nghi thiếu,
    // câu LRC không tìm thấy.
    final tail = <Widget>[
      if (verify != null && verify.insertedCount > 0)
        _InsertedLines(
          lines: [for (final i in verify.insertedIndexes.toList()..sort()) verify.lines[i]],
        ),
      if (result.remaining.isNotEmpty)
        _RemainingIssues(remaining: result.remaining),
      if (verify != null && verify.unresolved.isNotEmpty)
        _ReferenceList(
          title: 'Chưa xác nhận được (${verify.unresolved.length})',
          items: [for (final q in verify.unresolved) q.label],
        ),
      if (missing.isNotEmpty)
        _ReferenceList(
          title: 'Câu trong LRC có thể bị thiếu (${missing.length})',
          items: [
            for (final m in missing)
              m.from != null && m.to != null
                  ? '${m.text}  (giữa ${_fmtTime(m.from!)} và ${_fmtTime(m.to!)})'
                  : m.text,
          ],
        ),
      if (ref != null && ref.unmatchedRefLines.isNotEmpty)
        _ReferenceList(
          title: 'Câu trong LRC không tìm thấy (${ref.unmatchedRefLines.length})',
          items: ref.unmatchedRefLines,
        ),
    ];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                'Xem thay đổi',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(notes.join(' · '),
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
              child: Text(reviewNote,
                  style: TextStyle(
                      color: result.reviewFailed
                          ? Colors.orangeAccent
                          : Colors.white70,
                      fontSize: 13)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
              child: Text(refNote,
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
            ),
            if (verifyNote != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                child: Text(verifyNote,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 13)),
              ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: shown.length + (extra > 0 ? 1 : 0) + tail.length,
                separatorBuilder: (context, index) => const Divider(height: 12),
                itemBuilder: (_, i) {
                  final tailStart = shown.length + (extra > 0 ? 1 : 0);
                  if (i >= tailStart) return tail[i - tailStart];
                  if (i >= shown.length) {
                    return Text('... và $extra câu khác',
                        style: const TextStyle(color: Colors.white54));
                  }
                  final (before, after) = shown[i];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(before,
                          style: const TextStyle(
                              color: Colors.white54,
                              decoration: TextDecoration.lineThrough)),
                      const SizedBox(height: 2),
                      _AddedHighlight(
                        text: after,
                        addition: addedByAfter[after],
                      ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(canApply ? 'Huỷ' : 'Đóng'),
                    ),
                  ),
                  if (canApply) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF1DB954),
                            foregroundColor: Colors.black),
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Áp dụng'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _fmtTime(Duration d) {
  final m = d.inMinutes.toString().padLeft(2, '0');
  final sec = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$sec';
}

/// Câu sau khi sửa (xanh lá); các từ được bổ sung từ LRC in đậm + gạch chân.
class _AddedHighlight extends StatelessWidget {
  const _AddedHighlight({required this.text, this.addition});

  final String text;
  final ReferenceAddition? addition;

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF1DB954);
    final added = addition?.addedIndexes.toSet() ?? const <int>{};
    if (added.isEmpty) return Text(text, style: const TextStyle(color: green));
    final words = text.trim().split(RegExp(r'\s+'));
    return Text.rich(TextSpan(
      style: const TextStyle(color: green),
      children: [
        for (var i = 0; i < words.length; i++)
          TextSpan(
            text: i == 0 ? words[i] : ' ${words[i]}',
            style: added.contains(i)
                ? const TextStyle(
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.underline,
                    decorationColor: green)
                : null,
          ),
      ],
    ));
  }
}

/// Câu được chèn nhờ AI nghe lại xác nhận (xanh lá, biểu tượng tai nghe).
class _InsertedLines extends StatelessWidget {
  const _InsertedLines({required this.lines});

  final List<LyricLine> lines;

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF1DB954);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Câu chèn từ nghe lại (${lines.length})',
            style: const TextStyle(color: green, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2, right: 6),
                  child: Icon(Icons.headphones, size: 14, color: green),
                ),
                Expanded(
                  child: Text(
                    l.time == null ? l.text : '[${_fmtTime(l.time!)}] ${l.text}',
                    style: const TextStyle(color: green),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Danh sách câu LRC chỉ để báo (không tự sửa).
class _ReferenceList extends StatelessWidget {
  const _ReferenceList({required this.title, required this.items});

  final String title;
  final List<String> items;

  static const _maxShown = 30;

  @override
  Widget build(BuildContext context) {
    final shown = items.take(_maxShown).toList();
    final extra = items.length - shown.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                color: Colors.orangeAccent, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        for (final item in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(item, style: const TextStyle(color: Colors.white70)),
          ),
        if (extra > 0)
          Text('... và $extra câu khác',
              style: const TextStyle(color: Colors.white54)),
      ],
    );
  }
}

/// Mục "Cần kiểm tra lại": câu còn nghi vấn sau rà soát, từ nghi vấn tô cam.
class _RemainingIssues extends StatelessWidget {
  const _RemainingIssues({required this.remaining});

  final List<LineIssues> remaining;

  static const _maxShown = 30;

  @override
  Widget build(BuildContext context) {
    final shown = remaining.take(_maxShown).toList();
    final extra = remaining.length - shown.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Cần kiểm tra lại (${remaining.length})',
            style: const TextStyle(
                color: Colors.orangeAccent, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        for (final item in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text.rich(_highlight(item)),
          ),
        if (extra > 0)
          Text('... và $extra câu khác',
              style: const TextStyle(color: Colors.white54)),
      ],
    );
  }

  TextSpan _highlight(LineIssues item) {
    final flagged = {for (final i in item.issues) i.wordIndex};
    // Cùng cách đánh số từ như lintLine: token toàn dấu câu không được đếm.
    final words = item.text.trim().split(RegExp(r'\s+'));
    final hasWord = RegExp(r'[\p{L}\p{N}]', unicode: true);
    final spans = <InlineSpan>[];
    var idx = 0;
    for (var i = 0; i < words.length; i++) {
      final hit = hasWord.hasMatch(words[i]) && flagged.contains(idx++);
      spans.add(TextSpan(
        text: i == 0 ? words[i] : ' ${words[i]}',
        style: hit
            ? const TextStyle(
                color: Colors.orangeAccent, fontWeight: FontWeight.w700)
            : null,
      ));
    }
    return TextSpan(
        style: const TextStyle(color: Colors.white70), children: spans);
  }
}
