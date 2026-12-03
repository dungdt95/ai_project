import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../models/app_settings.dart';
import '../../models/live_turn.dart';
import 'live_translate_provider.dart';

/// Màn hình Nghe dịch trực tiếp: Hội thoại 2 chiều & Phụ đề nghe trực tiếp.
class LiveTranslateScreen extends ConsumerStatefulWidget {
  const LiveTranslateScreen({super.key});

  @override
  ConsumerState<LiveTranslateScreen> createState() =>
      _LiveTranslateScreenState();
}

class _LiveTranslateScreenState extends ConsumerState<LiveTranslateScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(liveTranslateProvider);
    final notifier = ref.read(liveTranslateProvider.notifier);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    ref.listen<int>(
      liveTranslateProvider.select((s) => s.turns.length),
      (prev, next) {
        if (next > (prev ?? 0)) {
          _scrollToBottom();
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Nghe dịch trực tiếp',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (state.mode == LiveTranslateMode.conversation)
            IconButton(
              tooltip: 'Lật nửa màn hình cho người đối diện',
              onPressed: notifier.toggleFlip,
              icon: Icon(
                Icons.screen_rotation_rounded,
                color: state.isFlipped ? scheme.primary : null,
              ),
            ),
          if (state.turns.isNotEmpty)
            IconButton(
              tooltip: 'Xóa phiên hiện tại',
              onPressed: state.isSavingMeeting ? null : notifier.clearTurns,
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      body: Column(
        children: [
          // Thanh chuyển đổi 2 chế độ
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<LiveTranslateMode>(
                segments: const [
                  ButtonSegment(
                    value: LiveTranslateMode.conversation,
                    icon: Icon(Icons.people_alt_outlined, size: 18),
                    label: Text('Hội thoại 2 chiều'),
                  ),
                  ButtonSegment(
                    value: LiveTranslateMode.subtitle,
                    icon: Icon(Icons.subtitles_outlined, size: 18),
                    label: Text('Phụ đề trực tiếp'),
                  ),
                ],
                selected: {state.mode},
                onSelectionChanged: (sel) => notifier.setMode(sel.first),
              ),
            ),
          ),

          // Thanh chọn cặp ngôn ngữ, văn phong Keigo, Furigana & TTS
          _OptionsStrip(state: state, notifier: notifier),

          if (state.infoNotice != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: Material(
                color: scheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: scheme.onTertiaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.infoNotice!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onTertiaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          if (state.errorMessage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: Material(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: scheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.errorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          if (state.isFlipped && state.mode == LiveTranslateMode.conversation)
            _FlippedPartnerBanner(
              latestTurn: state.turns.isNotEmpty ? state.turns.last : null,
              showReading: state.showReading,
            ),

          // Danh sách lượt hội thoại / phụ đề song ngữ
          Expanded(
            child: state.turns.isEmpty && state.streamingTurn == null
                ? _EmptyLiveView(mode: state.mode)
                : ListView.separated(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    itemCount:
                        state.turns.length + (state.streamingTurn != null ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final isStreamingItem = idx >= state.turns.length;
                      final turn = isStreamingItem
                          ? state.streamingTurn!
                          : state.turns[idx];
                      return _LiveTurnCard(
                        turn: turn,
                        showReading: state.showReading,
                        isStreaming: isStreamingItem,
                        onSpeak: () => notifier.speakTurn(turn),
                      );
                    },
                  ),
          ),

          if (state.isTranslating || state.isCapturing)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: state.isTranslating
                          ? null
                          : state.liveAmplitude.clamp(0.05, 1.0),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    state.isTranslating ? 'Đang dịch...' : 'Đang nghe...',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),

          // Điều khiển đáy màn hình theo từng chế độ
          if (state.mode == LiveTranslateMode.conversation)
            _ConversationControls(
              state: state,
              notifier: notifier,
              onOpenManualInput: () => _showManualTextDialog(context),
            )
          else
            _SubtitleControls(
              state: state,
              onToggleListening: () {
                if (state.isSubtitleListening) {
                  notifier.stopSubtitleListening();
                } else {
                  notifier.startSubtitleListening();
                }
              },
              onSaveAndSummarize: _handleSaveSubtitleSession,
            ),
        ],
      ),
    );
  }

  Future<void> _showManualTextDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    var side = 'left';

    final pair = ref.read(liveTranslateProvider).languagePair;
    final leftLabel = pair == LanguagePair.auto
        ? 'Tự động'
        : AppFormatters.languageLabelVi(pair.langA);
    final rightLabel = pair == LanguagePair.auto
        ? 'Nhật / Anh'
        : AppFormatters.languageLabelVi(pair.langB);

    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Nhập câu để dịch nhanh'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'left', label: Text(leftLabel)),
                  ButtonSegment(value: 'right', label: Text(rightLabel)),
                ],
                selected: {side},
                onSelectionChanged: (s) => setDialogState(() => side = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Nhập nội dung cần dịch...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text),
              child: const Text('Dịch ngay'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();

    if (text != null && text.trim().isNotEmpty && mounted) {
      await ref
          .read(liveTranslateProvider.notifier)
          .translateManualText(text, side: side);
    }
  }

  Future<void> _handleSaveSubtitleSession() async {
    final meetingId = await ref
        .read(liveTranslateProvider.notifier)
        .saveAndSummarizeSession();
    if (!mounted || meetingId == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Đã lưu phiên nghe dịch thành biên bản cuộc họp!'),
      ),
    );
    context.push('/meeting/$meetingId');
  }
}

class _OptionsStrip extends StatelessWidget {
  const _OptionsStrip({
    required this.state,
    required this.notifier,
  });

  final LiveTranslateState state;
  final LiveTranslateController notifier;

  @override
  Widget build(BuildContext context) {
    final showKeigo = state.languagePair == LanguagePair.viJa ||
        state.languagePair == LanguagePair.jaEn ||
        state.languagePair == LanguagePair.auto;

    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          if (state.mode == LiveTranslateMode.conversation) ...[
            for (final pair in LanguagePair.values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(pair.labelVi),
                  selected: state.languagePair == pair,
                  onSelected: (_) => notifier.setLanguagePair(pair),
                ),
              ),
          ] else ...[
            for (final engine in LiveSubtitleEngine.values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  avatar: Icon(
                    engine == LiveSubtitleEngine.websocket
                        ? Icons.bolt_rounded
                        : Icons.http_rounded,
                    size: 16,
                  ),
                  label: Text(engine.labelVi),
                  selected: state.subtitleEngine == engine,
                  onSelected: (_) => notifier.setSubtitleEngine(engine),
                ),
              ),
          ],
          if (showKeigo)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ActionChip(
                avatar: const Icon(Icons.record_voice_over_outlined, size: 16),
                label: Text(
                  state.politeness == JapanesePoliteness.keigo
                      ? 'Nhật: Keigo'
                      : 'Nhật: Thân mật',
                ),
                onPressed: () {
                  notifier.setPoliteness(
                    state.politeness == JapanesePoliteness.keigo
                        ? JapanesePoliteness.casual
                        : JapanesePoliteness.keigo,
                  );
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: FilterChip(
              label: const Text('Furigana'),
              selected: state.showReading,
              onSelected: notifier.setShowReading,
            ),
          ),
          if (state.mode == LiveTranslateMode.conversation)
            FilterChip(
              avatar: const Icon(Icons.volume_up_outlined, size: 16),
              label: const Text('Tự đọc TTS'),
              selected: state.autoTts,
              onSelected: notifier.setAutoTts,
            ),
        ],
      ),
    );
  }
}

class _FlippedPartnerBanner extends StatelessWidget {
  const _FlippedPartnerBanner({
    required this.latestTurn,
    required this.showReading,
  });

  final LiveTurn? latestTurn;
  final bool showReading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Transform.rotate(
      angle: math.pi,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: latestTurn == null
            ? Text(
                'Màn hình lật cho người đối diện',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: scheme.onSecondaryContainer,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    latestTurn!.translatedText,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                  if (showReading &&
                      latestTurn!.reading != null &&
                      latestTurn!.reading!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      latestTurn!.reading!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSecondaryContainer.withAlpha(210),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _LiveTurnCard extends StatelessWidget {
  const _LiveTurnCard({
    required this.turn,
    required this.showReading,
    this.isStreaming = false,
    required this.onSpeak,
  });

  final LiveTurn turn;
  final bool showReading;
  final bool isStreaming;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isRight = turn.speakerSide == 'right';

    return Card(
      color: isStreaming
          ? scheme.tertiaryContainer.withAlpha(90)
          : (isRight ? scheme.primaryContainer.withAlpha(75) : null),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                LanguageBadge(languageCode: turn.detectedLang, compact: true),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.arrow_forward_rounded, size: 14),
                ),
                LanguageBadge(languageCode: turn.targetLang, compact: true),
                if (isStreaming) ...[
                  const SizedBox(width: 8),
                  Text(
                    'Đang dịch trực tiếp...',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const Spacer(),
                Text(
                  turn.timestampMs != null
                      ? AppFormatters.formatDurationMs(turn.timestampMs!)
                      : AppFormatters.formatShortTime(turn.createdAt),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Đọc bản dịch',
                  onPressed: onSpeak,
                  icon: const Icon(Icons.volume_up_outlined, size: 19),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              turn.originalText,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (showReading &&
                turn.reading != null &&
                turn.reading!.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                turn.reading!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.primary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              turn.translatedText,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConversationControls extends StatelessWidget {
  const _ConversationControls({
    required this.state,
    required this.notifier,
    required this.onOpenManualInput,
  });

  final LiveTranslateState state;
  final LiveTranslateController notifier;
  final VoidCallback onOpenManualInput;

  @override
  Widget build(BuildContext context) {
    final pair = state.languagePair;
    final leftLabel = pair == LanguagePair.auto
        ? 'Nói tự động'
        : 'Nói ${AppFormatters.languageLabelVi(pair.langA)}';
    final rightLabel = pair == LanguagePair.auto
        ? 'Nói Nhật / Anh'
        : 'Nói ${AppFormatters.languageLabelVi(pair.langB)}';

    final leftActive = state.activeListeningSide == 'left';
    final rightActive = state.activeListeningSide == 'right';
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          border: Border(
            top: BorderSide(color: scheme.outlineVariant.withAlpha(120)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: state.isTranslating && !leftActive
                    ? null
                    : () => notifier.toggleConversationMic('left'),
                style: FilledButton.styleFrom(
                  backgroundColor: leftActive ? scheme.error : scheme.primary,
                  foregroundColor: leftActive ? scheme.onError : scheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: Icon(leftActive ? Icons.stop_rounded : Icons.mic_rounded),
                label: Text(
                  leftActive ? 'Dừng' : leftLabel,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'Nhập câu bằng bàn phím',
              onPressed: state.isTranslating ? null : onOpenManualInput,
              icon: const Icon(Icons.keyboard_alt_outlined),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: state.isTranslating && !rightActive
                    ? null
                    : () => notifier.toggleConversationMic('right'),
                style: FilledButton.styleFrom(
                  backgroundColor:
                      rightActive ? scheme.error : scheme.secondaryContainer,
                  foregroundColor: rightActive
                      ? scheme.onError
                      : scheme.onSecondaryContainer,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: Icon(rightActive ? Icons.stop_rounded : Icons.mic_rounded),
                label: Text(
                  rightActive ? 'Dừng' : rightLabel,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubtitleControls extends StatelessWidget {
  const _SubtitleControls({
    required this.state,
    required this.onToggleListening,
    required this.onSaveAndSummarize,
  });

  final LiveTranslateState state;
  final VoidCallback onToggleListening;
  final VoidCallback onSaveAndSummarize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          border: Border(
            top: BorderSide(color: scheme.outlineVariant.withAlpha(120)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: state.isSavingMeeting ? null : onToggleListening,
                style: FilledButton.styleFrom(
                  backgroundColor:
                      state.isSubtitleListening ? scheme.error : scheme.primary,
                  foregroundColor: state.isSubtitleListening
                      ? scheme.onError
                      : scheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: Icon(
                  state.isSubtitleListening
                      ? Icons.stop_circle_outlined
                      : Icons.hearing_rounded,
                ),
                label: Text(
                  state.isSubtitleListening
                      ? (state.turns.isNotEmpty
                          ? 'Dừng nghe'
                          : 'Dừng nghe phụ đề')
                      : (state.turns.isNotEmpty
                          ? 'Nghe tiếp'
                          : 'Bắt đầu nghe phụ đề'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (state.turns.isNotEmpty) ...[
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: state.isSavingMeeting ? null : onSaveAndSummarize,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
                icon: state.isSavingMeeting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.summarize_outlined),
                label: const Text('Lưu & Tóm tắt'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyLiveView extends StatelessWidget {
  const _EmptyLiveView({required this.mode});

  final LiveTranslateMode mode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isSubtitle = mode == LiveTranslateMode.subtitle;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSubtitle ? Icons.subtitles_outlined : Icons.translate_rounded,
              size: 60,
              color: scheme.primary.withAlpha(170),
            ),
            const SizedBox(height: 14),
            Text(
              isSubtitle
                  ? 'Phụ đề nghe dịch liên tục'
                  : 'Hội thoại song ngữ 2 chiều',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isSubtitle
                  ? 'Đặt điện thoại gần loa cuộc họp hoặc người thuyết trình. Hệ thống tự cắt nhịp nghỉ (VAD), giữ sáng màn hình và hiển thị phụ đề tiếng Việt theo thời gian thực.'
                  : 'Chọn cặp ngôn ngữ Việt – Nhật – Anh, văn phong tiếng Nhật (Keigo / Thân mật) và chạm nút micro để dịch nhanh 2 chiều.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
