import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/config/app_config.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/audio_player_service.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../models/action_item.dart';
import '../../models/meeting.dart';
import '../../models/meeting_chat_message.dart';
import '../../models/meeting_status.dart';
import '../../models/transcript_segment.dart';
import 'meeting_detail_provider.dart';

/// Màn hình Chi tiết cuộc họp: Audio Player đồng bộ + Tab Tóm tắt / Transcript / Hỏi AI.
class MeetingDetailScreen extends ConsumerStatefulWidget {
  const MeetingDetailScreen({
    super.key,
    required this.meetingId,
  });

  final String meetingId;

  @override
  ConsumerState<MeetingDetailScreen> createState() =>
      _MeetingDetailScreenState();
}

class _MeetingDetailScreenState extends ConsumerState<MeetingDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();

  bool? _readingOverride;
  String? _loadedAudioPath;
  String? _audioLoadError;
  late final AudioPlayerService _playerService;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _playerService = ref.read(audioPlayerServiceProvider);
  }

  @override
  void dispose() {
    _playerService.stop();
    _tabController.dispose();
    _chatController.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  Future<void> _ensureAudioLoaded(String? audioPath) async {
    if (audioPath == null || audioPath.trim().isEmpty) return;
    if (_loadedAudioPath == audioPath) return;
    _loadedAudioPath = audioPath;

    try {
      await _playerService.loadFile(audioPath);
      if (mounted) {
        setState(() {
          _audioLoadError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _audioLoadError = 'Không phát được file ghi âm: $e';
        });
      }
    }
  }

  Future<void> _seekAndPlay(int timestampMs) async {
    final detail = ref.read(meetingDetailProvider(widget.meetingId)).value;
    final path = detail?.meeting.audioPath;
    if (path == null || path.trim().isEmpty) {
      _showSnack('Cuộc họp này không có file ghi âm đính kèm.');
      return;
    }

    try {
      await _ensureAudioLoaded(path);
      await _playerService.seek(Duration(milliseconds: timestampMs));
      await _playerService.play();
    } catch (e) {
      _showSnack('Không thể tua tới vị trí này: $e');
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(meetingDetailProvider(widget.meetingId));
    final progress = ref.watch(
      analysisProgressProvider.select((m) => m[widget.meetingId]),
    );
    final defaultShowReading = ref.watch(
      settingsProvider.select((s) => s.value?.showJapaneseReading ?? true),
    );
    final showReading = _readingOverride ?? defaultShowReading;

    // Khi tiến trình phân tích kết thúc, tự động tải lại chi tiết cuộc họp.
    ref.listen<AnalysisProgress?>(
      analysisProgressProvider.select((m) => m[widget.meetingId]),
      (prev, next) {
        if (prev != null && next == null) {
          ref.read(meetingDetailProvider(widget.meetingId).notifier).reload();
        }
      },
    );

    return detailAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Chi tiết cuộc họp')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Chi tiết cuộc họp')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, size: 48),
                const SizedBox(height: 12),
                Text('Lỗi: $err', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref
                      .read(meetingDetailProvider(widget.meetingId).notifier)
                      .reload(),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (detail) {
        final meeting = detail.meeting;
        if (meeting.audioPath != null && _loadedAudioPath != meeting.audioPath) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _ensureAudioLoaded(meeting.audioPath);
          });
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(
              meeting.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: meeting.isStarred ? 'Bỏ yêu thích' : 'Đánh dấu sao',
                onPressed: () => ref
                    .read(meetingDetailProvider(widget.meetingId).notifier)
                    .toggleStar(),
                icon: Icon(
                  meeting.isStarred
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: meeting.isStarred ? Colors.amber.shade700 : null,
                ),
              ),
              IconButton(
                tooltip: 'Chia sẻ biên bản Markdown',
                onPressed: () => _shareMarkdown(context, detail, showReading),
                icon: const Icon(Icons.share_outlined),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  switch (value) {
                    case 'copy':
                      _copyMarkdown(detail, showReading);
                    case 'rename':
                      _showRenameTitleDialog(context, meeting);
                    case 'tags':
                      _showEditTagsDialog(context, meeting);
                    case 'reanalyze':
                      ref
                          .read(
                            meetingDetailProvider(widget.meetingId).notifier,
                          )
                          .analyzeMeeting();
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'copy',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.copy_rounded),
                      title: Text('Sao chép Markdown'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'rename',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Đổi tiêu đề cuộc họp'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'tags',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.label_outline_rounded),
                      title: Text('Chỉnh sửa nhãn'),
                    ),
                  ),
                  if (meeting.audioPath != null && progress == null)
                    const PopupMenuItem(
                      value: 'reanalyze',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.auto_awesome_rounded),
                        title: Text('Phân tích lại với AI'),
                      ),
                    ),
                ],
              ),
            ],
            bottom: TabBar(
              controller: _tabController,
              tabs: const [
                Tab(text: 'Tóm tắt'),
                Tab(text: 'Transcript'),
                Tab(text: 'Hỏi AI'),
              ],
            ),
          ),
          body: Column(
            children: [
              if (meeting.audioPath != null)
                _AudioPlayerBar(
                  playerService: _playerService,
                  fallbackDurationMs: meeting.durationMs,
                  errorText: _audioLoadError,
                ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _SummaryTab(
                      detail: detail,
                      progress: progress,
                      onAnalyze: () => ref
                          .read(
                            meetingDetailProvider(widget.meetingId).notifier,
                          )
                          .analyzeMeeting(),
                      onToggleActionItem: (id) => ref
                          .read(
                            meetingDetailProvider(widget.meetingId).notifier,
                          )
                          .toggleActionItem(id),
                      onConfigureReminder: _handleConfigureReminder,
                      onSeekMs: _seekAndPlay,
                    ),
                    _TranscriptTab(
                      segments: detail.segments,
                      playerService: _playerService,
                      showReading: showReading,
                      onToggleReading: (v) {
                        setState(() {
                          _readingOverride = v;
                        });
                      },
                      onTapSegment: (seg) => _seekAndPlay(seg.startMs),
                      onRenameSpeaker: (oldName) =>
                          _showRenameSpeakerDialog(context, oldName),
                    ),
                    _AskAiTab(
                      messages: detail.chatMessages,
                      isAsking: detail.isAskingAi,
                      errorText: detail.chatError,
                      controller: _chatController,
                      scrollController: _chatScrollController,
                      onSend: (q) async {
                        _chatController.clear();
                        await ref
                            .read(
                              meetingDetailProvider(widget.meetingId).notifier,
                            )
                            .askQuestion(q);
                        if (_chatScrollController.hasClients) {
                          unawaited(
                            _chatScrollController.animateTo(
                              _chatScrollController.position.maxScrollExtent,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                            ),
                          );
                        }
                      },
                      onClearChat: () => ref
                          .read(
                            meetingDetailProvider(widget.meetingId).notifier,
                          )
                          .clearChat(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _copyMarkdown(
    MeetingDetailData detail,
    bool showReading,
  ) async {
    final md = ref.read(exportServiceProvider).formatMeetingMarkdown(
          detail.meeting,
          detail.segments,
          detail.actionItems,
          bookmarks: detail.bookmarks,
          includeReading: showReading,
        );
    await Clipboard.setData(ClipboardData(text: md));
    _showSnack('Đã sao chép biên bản Markdown vào clipboard.');
  }

  Future<void> _shareMarkdown(
    BuildContext context,
    MeetingDetailData detail,
    bool showReading,
  ) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    await ref.read(exportServiceProvider).shareMeetingMarkdown(
          detail.meeting,
          detail.segments,
          detail.actionItems,
          bookmarks: detail.bookmarks,
          includeReading: showReading,
          sharePositionOrigin: origin,
        );
  }

  Future<void> _showRenameTitleDialog(
    BuildContext context,
    Meeting meeting,
  ) async {
    final ctrl = TextEditingController(text: meeting.title);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đổi tiêu đề cuộc họp'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Tiêu đề mới'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (result != null && result.trim().isNotEmpty && mounted) {
      await ref
          .read(meetingDetailProvider(widget.meetingId).notifier)
          .renameTitle(result.trim());
    }
  }

  Future<void> _showEditTagsDialog(
    BuildContext context,
    Meeting meeting,
  ) async {
    final selected = Set<String>.from(meeting.tags);
    final updated = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Chỉnh sửa nhãn'),
          content: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in AppConfig.defaultTags)
                FilterChip(
                  label: Text(tag),
                  selected: selected.contains(tag),
                  onSelected: (val) {
                    setDialogState(() {
                      if (val) {
                        selected.add(tag);
                      } else {
                        selected.remove(tag);
                      }
                    });
                  },
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(selected.toList()),
              child: const Text('Áp dụng'),
            ),
          ],
        ),
      ),
    );

    if (updated != null && mounted) {
      await ref
          .read(meetingDetailProvider(widget.meetingId).notifier)
          .updateTags(updated);
    }
  }

  Future<void> _showRenameSpeakerDialog(
    BuildContext context,
    String oldSpeaker,
  ) async {
    final ctrl = TextEditingController(text: oldSpeaker);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đổi tên người nói hàng loạt'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mọi câu nói và đầu việc gắn nhãn "$oldSpeaker" sẽ được cập nhật.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Tên thật (VD: Anh Minh, Tanaka-san)',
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
            child: const Text('Đổi hàng loạt'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (newName != null &&
        newName.trim().isNotEmpty &&
        newName.trim() != oldSpeaker &&
        mounted) {
      await ref
          .read(meetingDetailProvider(widget.meetingId).notifier)
          .renameSpeaker(
            oldSpeakerLabel: oldSpeaker,
            newSpeakerLabel: newName.trim(),
          );
      _showSnack('Đã đổi "$oldSpeaker" thành "${newName.trim()}".');
    }
  }

  Future<void> _handleConfigureReminder(ActionItem item) async {
    if (item.reminderAt != null) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Nhắc việc Action Item'),
          content: Text(
            'Đang đặt lịch nhắc lúc ${DateFormat('dd/MM/yyyy • HH:mm').format(item.reminderAt!)} cho:\n"${item.task}"',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('cancel_reminder'),
              child: Text(
                'Hủy nhắc nhở',
                style: TextStyle(color: Theme.of(ctx).colorScheme.error),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Đóng'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('reschedule'),
              child: const Text('Đổi giờ nhắc'),
            ),
          ],
        ),
      );
      if (!mounted || choice == null) return;
      if (choice == 'cancel_reminder') {
        await ref
            .read(meetingDetailProvider(widget.meetingId).notifier)
            .setActionItemReminder(item, null);
        _showSnack('Đã hủy nhắc nhở.');
        return;
      }
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    DateTime initialDate = tomorrow;
    if (item.reminderAt != null && item.reminderAt!.isAfter(now)) {
      initialDate = DateTime(
        item.reminderAt!.year,
        item.reminderAt!.month,
        item.reminderAt!.day,
      );
    } else if (item.dueDate != null && item.dueDate!.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(item.dueDate!.trim());
      if (parsed != null && !parsed.isBefore(today)) {
        initialDate = DateTime(parsed.year, parsed.month, parsed.day);
      }
    }

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365 * 2)),
      helpText: 'Chọn ngày nhắc việc',
    );
    if (!mounted || pickedDate == null) return;

    final initialTime = item.reminderAt != null
        ? TimeOfDay.fromDateTime(item.reminderAt!)
        : const TimeOfDay(hour: 9, minute: 0);
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: 'Chọn giờ nhắc việc',
    );
    if (!mounted || pickedTime == null) return;

    final scheduledAt = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    if (!scheduledAt.isAfter(DateTime.now())) {
      _showSnack('Vui lòng chọn thời gian ở tương lai.');
      return;
    }

    try {
      await ref
          .read(meetingDetailProvider(widget.meetingId).notifier)
          .setActionItemReminder(item, scheduledAt);
      _showSnack(
        'Đã đặt nhắc nhở lúc ${DateFormat('dd/MM/yyyy HH:mm').format(scheduledAt)}.',
      );
    } catch (e) {
      _showSnack('Không đặt được lịch nhắc: $e');
    }
  }
}

class _AudioPlayerBar extends StatelessWidget {
  const _AudioPlayerBar({
    required this.playerService,
    required this.fallbackDurationMs,
    this.errorText,
  });

  final AudioPlayerService playerService;
  final int fallbackDurationMs;
  final String? errorText;

  static const _speeds = [1.0, 1.5, 2.0];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (errorText != null) {
      return Material(
        color: scheme.errorContainer.withAlpha(140),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.volume_off_rounded, size: 18, color: scheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Material(
      color: scheme.surfaceContainerLow,
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: StreamBuilder<Duration>(
          stream: playerService.positionStream,
          initialData: playerService.currentPosition,
          builder: (context, posSnap) {
            return StreamBuilder<Duration?>(
              stream: playerService.durationStream,
              initialData: playerService.currentDuration,
              builder: (context, durSnap) {
                final position = posSnap.data ?? Duration.zero;
                final total = durSnap.data ??
                    Duration(milliseconds: math.max(fallbackDurationMs, 0));
                final maxMs = math.max(total.inMilliseconds, 1).toDouble();
                final posMs = position.inMilliseconds
                    .clamp(0, maxMs.round())
                    .toDouble();

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          AppFormatters.formatDuration(position),
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                            ),
                            child: Slider(
                              value: posMs,
                              min: 0,
                              max: maxMs,
                              onChanged: (v) {
                                playerService.seek(
                                  Duration(milliseconds: v.round()),
                                );
                              },
                            ),
                          ),
                        ),
                        Text(
                          AppFormatters.formatDuration(total),
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: 'Tua lùi 15 giây',
                          onPressed: () => playerService.seekRelative(
                            const Duration(seconds: -15),
                          ),
                          icon: const Icon(Icons.fast_rewind_rounded),
                        ),
                        const SizedBox(width: 4),
                        StreamBuilder<PlayerState>(
                          stream: playerService.playerStateStream,
                          builder: (context, stateSnap) {
                            final isPlaying = playerService.isPlaying &&
                                stateSnap.data?.processingState !=
                                    ProcessingState.completed;
                            return FilledButton.tonal(
                              onPressed: playerService.togglePlayPause,
                              style: FilledButton.styleFrom(
                                shape: const CircleBorder(),
                                padding: const EdgeInsets.all(10),
                              ),
                              child: Icon(
                                isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: 26,
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Tua tới 15 giây',
                          onPressed: () => playerService.seekRelative(
                            const Duration(seconds: 15),
                          ),
                          icon: const Icon(Icons.fast_forward_rounded),
                        ),
                        const SizedBox(width: 12),
                        StreamBuilder<double>(
                          stream: playerService.speedStream,
                          initialData: playerService.currentSpeed,
                          builder: (context, speedSnap) {
                            final current = speedSnap.data ?? 1.0;
                            return ActionChip(
                              label: Text(
                                '${current.toStringAsFixed(1)}x',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              onPressed: () {
                                final idx = _speeds.indexWhere(
                                  (s) => (s - current).abs() < 0.05,
                                );
                                final next = _speeds[(idx + 1) % _speeds.length];
                                playerService.setSpeed(next);
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _SummaryTab extends StatelessWidget {
  const _SummaryTab({
    required this.detail,
    required this.progress,
    required this.onAnalyze,
    required this.onToggleActionItem,
    required this.onConfigureReminder,
    required this.onSeekMs,
  });

  final MeetingDetailData detail;
  final AnalysisProgress? progress;
  final VoidCallback onAnalyze;
  final ValueChanged<String> onToggleActionItem;
  final ValueChanged<ActionItem> onConfigureReminder;
  final ValueChanged<int> onSeekMs;

  @override
  Widget build(BuildContext context) {
    final meeting = detail.meeting;
    final summary = meeting.summary;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        // Metadata header
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            MeetingStatusBadge(status: meeting.status),
            for (final lang in meeting.detectedLanguages)
              LanguageBadge(languageCode: lang),
            for (final tag in meeting.tags)
              Chip(
                label: Text(tag),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${AppFormatters.formatDateTime(meeting.createdAt)} • Thời lượng ${AppFormatters.formatDurationMs(meeting.durationMs)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),

        if (progress != null ||
            meeting.status == MeetingStatus.uploading ||
            meeting.status == MeetingStatus.processing) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          progress?.stage ?? 'AI đang xử lý cuộc họp...',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: progress != null &&
                            progress!.progress > 0 &&
                            progress!.progress < 1
                        ? progress!.progress
                        : null,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ] else if (meeting.status == MeetingStatus.recorded ||
            meeting.status == MeetingStatus.failed) ...[
          Card(
            color: meeting.status == MeetingStatus.failed
                ? scheme.errorContainer.withAlpha(140)
                : scheme.primaryContainer.withAlpha(110),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    meeting.status == MeetingStatus.failed
                        ? 'Phân tích AI chưa thành công'
                        : 'Bản ghi đang chờ phân tích AI',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    meeting.errorMessage ??
                        'File ghi âm đã lưu an toàn trên thiết bị. Bấm nút bên dưới để AI bóc băng đa ngôn ngữ và tóm tắt tiếng Việt.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (meeting.audioPath != null) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: onAnalyze,
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: Text(
                        meeting.status == MeetingStatus.failed
                            ? 'Phân tích lại'
                            : 'Phân tích AI ngay',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        if (summary != null && !summary.isEmpty) ...[
          _SectionCard(
            icon: Icons.summarize_outlined,
            title: '1. Tóm tắt nhanh',
            child: SelectableText(
              summary.overview.isNotEmpty
                  ? summary.overview
                  : 'Chưa có tóm tắt.',
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
          ),
          if (summary.keyPoints.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SectionCard(
              icon: Icons.topic_outlined,
              title: '2. Nội dung thảo luận chính',
              child: _BulletList(items: summary.keyPoints),
            ),
          ],
          if (summary.decisions.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SectionCard(
              icon: Icons.gavel_rounded,
              title: '3. Quyết định đã chốt',
              child: _BulletList(items: summary.decisions),
            ),
          ],
          const SizedBox(height: 12),
          _SectionCard(
            icon: Icons.checklist_rounded,
            title: '4. Đầu việc cần làm (${detail.actionItems.length})',
            child: detail.actionItems.isEmpty
                ? Text(
                    'Không có đầu việc cụ thể được giao trong cuộc họp.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                : Column(
                    children: [
                      for (final item in detail.actionItems)
                        _ActionItemTile(
                          item: item,
                          onToggle: () => onToggleActionItem(item.id),
                          onConfigureReminder: () => onConfigureReminder(item),
                        ),
                    ],
                  ),
          ),
          if (summary.openQuestions.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SectionCard(
              icon: Icons.help_outline_rounded,
              title: '5. Vấn đề còn bỏ ngỏ / Cần làm rõ',
              child: _BulletList(items: summary.openQuestions),
            ),
          ],
        ],

        if (detail.bookmarks.isNotEmpty) ...[
          const SizedBox(height: 12),
          _SectionCard(
            icon: Icons.bookmark_outline_rounded,
            title: 'Mốc đánh dấu quan trọng (${detail.bookmarks.length})',
            child: Column(
              children: [
                for (final bm in detail.bookmarks)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: ActionChip(
                      label: Text(
                        AppFormatters.formatDurationMs(bm.timestampMs),
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      onPressed: () => onSeekMs(bm.timestampMs),
                    ),
                    title: Text(bm.note),
                    onTap: () => onSeekMs(bm.timestampMs),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _BulletList extends StatelessWidget {
  const _BulletList({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == items.length - 1 ? 0 : 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('•  ', style: TextStyle(fontWeight: FontWeight.bold)),
                Expanded(
                  child: SelectableText(
                    items[i],
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ActionItemTile extends StatelessWidget {
  const _ActionItemTile({
    required this.item,
    required this.onToggle,
    required this.onConfigureReminder,
  });

  final ActionItem item;
  final VoidCallback onToggle;
  final VoidCallback onConfigureReminder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasReminder = item.reminderAt != null && !item.isCompleted;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: CheckboxListTile(
            value: item.isCompleted,
            onChanged: (_) => onToggle(),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              item.task,
              style: theme.textTheme.bodyMedium?.copyWith(
                decoration:
                    item.isCompleted ? TextDecoration.lineThrough : null,
                color: item.isCompleted ? scheme.onSurfaceVariant : null,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Phụ trách: ${item.assignee}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (item.dueDate != null && item.dueDate!.isNotEmpty)
                    Text(
                      'Hạn: ${item.dueDate}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  if (hasReminder)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.notifications_active_rounded,
                            size: 12,
                            color: scheme.onPrimaryContainer,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            DateFormat('dd/MM HH:mm').format(item.reminderAt!),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: hasReminder ? 'Sửa / hủy nhắc việc' : 'Đặt lịch nhắc việc',
          onPressed: item.isCompleted ? null : onConfigureReminder,
          icon: Icon(
            hasReminder
                ? Icons.notifications_active_rounded
                : Icons.notifications_none_rounded,
            size: 20,
            color: hasReminder ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _TranscriptTab extends StatelessWidget {
  const _TranscriptTab({
    required this.segments,
    required this.playerService,
    required this.showReading,
    required this.onToggleReading,
    required this.onTapSegment,
    required this.onRenameSpeaker,
  });

  final List<TranscriptSegment> segments;
  final AudioPlayerService playerService;
  final bool showReading;
  final ValueChanged<bool> onToggleReading;
  final ValueChanged<TranscriptSegment> onTapSegment;
  final ValueChanged<String> onRenameSpeaker;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasJapanese = segments.any((s) => s.languageCode == 'ja');

    if (segments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Chưa có transcript cho cuộc họp này.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Chạm vào câu để phát audio • Chạm tên để đổi hàng loạt',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (hasJapanese)
                FilterChip(
                  label: const Text('Furigana'),
                  selected: showReading,
                  onSelected: onToggleReading,
                ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<Duration>(
            stream: playerService.positionStream,
            initialData: playerService.currentPosition,
            builder: (context, posSnap) {
              final currentMs = (posSnap.data ?? Duration.zero).inMilliseconds;

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                itemCount: segments.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, idx) {
                  final seg = segments[idx];
                  final isCurrent = currentMs > 0 &&
                      currentMs >= seg.startMs &&
                      currentMs <= seg.endMs;

                  return Card(
                    color: isCurrent
                        ? scheme.primaryContainer.withAlpha(105)
                        : null,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onTapSegment(seg),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => onRenameSpeaker(seg.speakerLabel),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: scheme.secondaryContainer,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.person_outline_rounded,
                                          size: 14,
                                          color: scheme.onSecondaryContainer,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          seg.speakerLabel,
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: scheme.onSecondaryContainer,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                LanguageBadge(
                                  languageCode: seg.languageCode,
                                  compact: true,
                                ),
                                const Spacer(),
                                Text(
                                  AppFormatters.formatDurationMs(seg.startMs),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              seg.originalText,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w500,
                                height: 1.4,
                              ),
                            ),
                            if (showReading &&
                                seg.languageCode == 'ja' &&
                                seg.reading != null &&
                                seg.reading!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                seg.reading!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.primary,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                            if (seg.viText.isNotEmpty &&
                                seg.viText != seg.originalText) ...[
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest
                                      .withAlpha(110),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  seg.viText,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AskAiTab extends StatelessWidget {
  const _AskAiTab({
    required this.messages,
    required this.isAsking,
    required this.errorText,
    required this.controller,
    required this.scrollController,
    required this.onSend,
    required this.onClearChat,
  });

  final List<MeetingChatMessage> messages;
  final bool isAsking;
  final String? errorText;
  final TextEditingController controller;
  final ScrollController scrollController;
  final ValueChanged<String> onSend;
  final VoidCallback onClearChat;

  static const _quickPrompts = [
    'Tóm tắt các quyết định quan trọng nhất?',
    'Liệt kê đầu việc và người phụ trách?',
    'Có rủi ro hoặc điểm nào cần làm rõ?',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      children: [
        if (messages.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: isAsking ? null : onClearChat,
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('Xóa lịch sử hỏi đáp'),
              ),
            ),
          ),
        Expanded(
          child: messages.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Icon(
                      Icons.forum_outlined,
                      size: 48,
                      color: scheme.primary.withAlpha(170),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Hỏi đáp AI về cuộc họp này',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Đặt câu hỏi bằng tiếng Việt để tra cứu nhanh chi tiết đã trao đổi trong bản ghi.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final prompt in _quickPrompts)
                          ActionChip(
                            label: Text(prompt),
                            onPressed: isAsking ? null : () => onSend(prompt),
                          ),
                      ],
                    ),
                  ],
                )
              : ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  itemCount: messages.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final msg = messages[idx];
                    return Align(
                      alignment: msg.isUser
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: msg.isUser
                                ? scheme.primaryContainer
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: SelectableText(
                            msg.content,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: msg.isUser
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurface,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (isAsking)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: LinearProgressIndicator(),
          ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Text(
              errorText!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (value) {
                      if (!isAsking && value.trim().isNotEmpty) {
                        onSend(value);
                      }
                    },
                    decoration: const InputDecoration(
                      hintText: 'VD: Khách hàng chốt ngân sách bao nhiêu?',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: isAsking
                      ? null
                      : () {
                          if (controller.text.trim().isNotEmpty) {
                            onSend(controller.text);
                          }
                        },
                  icon: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
