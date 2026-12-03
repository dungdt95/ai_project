import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/utils/formatters.dart';
import '../../models/meeting.dart';
import 'recorder_provider.dart';

/// Màn hình Ghi âm nền bền bỉ (AAC/M4A 16kHz mono) + sóng âm + Bookmark + Import.
class RecorderScreen extends ConsumerStatefulWidget {
  const RecorderScreen({super.key});

  @override
  ConsumerState<RecorderScreen> createState() => _RecorderScreenState();
}

class _RecorderScreenState extends ConsumerState<RecorderScreen> {
  @override
  Widget build(BuildContext context) {
    final recState = ref.watch(recorderProvider);
    final notifier = ref.read(recorderProvider.notifier);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Ghi âm cuộc họp',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (!recState.isRecordingOrPaused &&
              recState.phase != RecorderPhase.busy)
            TextButton.icon(
              onPressed: _handleImport,
              icon: const Icon(Icons.audio_file_outlined),
              label: const Text('Import file'),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Trạng thái & Đồng hồ đếm giờ
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 22,
                  ),
                  child: Column(
                    children: [
                      _StatusPill(phase: recState.phase),
                      const SizedBox(height: 16),
                      Text(
                        AppFormatters.formatDurationMs(
                          recState.durationMs,
                          forceHours: true,
                        ),
                        style: theme.textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'AAC / M4A • 16kHz Mono • Ghi âm chạy nền an toàn',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                      // Biểu đồ sóng âm trực tiếp
                      SizedBox(
                        height: 84,
                        width: double.infinity,
                        child: _WaveformView(
                          samples: recState.waveform,
                          isActive: recState.phase == RecorderPhase.recording,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (recState.errorMessage != null) ...[
                const SizedBox(height: 12),
                Material(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: scheme.onErrorContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            recState.errorMessage!,
                            style: TextStyle(color: scheme.onErrorContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // Chọn nhãn phân loại
              Text(
                'Nhãn cuộc họp',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final tag in AppConfig.defaultTags)
                    FilterChip(
                      label: Text(tag),
                      selected: recState.selectedTags.contains(tag),
                      onSelected: (_) => notifier.toggleTag(tag),
                    ),
                ],
              ),

              const SizedBox(height: 24),

              // Nút điều khiển chính
              if (!recState.isRecordingOrPaused) ...[
                Center(
                  child: Column(
                    children: [
                      SizedBox(
                        width: 96,
                        height: 96,
                        child: FilledButton(
                          onPressed: recState.phase == RecorderPhase.busy
                              ? null
                              : () => notifier.startRecording(),
                          style: FilledButton.styleFrom(
                            shape: const CircleBorder(),
                            backgroundColor: scheme.error,
                            foregroundColor: scheme.onError,
                            padding: EdgeInsets.zero,
                          ),
                          child: recState.phase == RecorderPhase.busy
                              ? const CircularProgressIndicator(
                                  color: Colors.white,
                                )
                              : const Icon(Icons.mic_rounded, size: 42),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Chạm để bắt đầu ghi âm',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: recState.phase == RecorderPhase.busy
                      ? null
                      : _handleImport,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text(
                    'Import file ghi âm có sẵn (.m4a, .mp3, .wav)',
                  ),
                ),
              ] else ...[
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 14,
                  runSpacing: 12,
                  children: [
                    // Hủy bản ghi
                    OutlinedButton.icon(
                      onPressed: () => _confirmCancel(context),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Hủy'),
                    ),
                    // Tạm dừng / Tiếp tục
                    FilledButton.tonalIcon(
                      onPressed: recState.phase == RecorderPhase.recording
                          ? () => notifier.pauseRecording()
                          : () => notifier.resumeRecording(),
                      icon: Icon(
                        recState.phase == RecorderPhase.recording
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(
                        recState.phase == RecorderPhase.recording
                            ? 'Tạm dừng'
                            : 'Tiếp tục',
                      ),
                    ),
                    // Dừng & Lưu
                    FilledButton.icon(
                      onPressed: _handleStopAndSave,
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.error,
                        foregroundColor: scheme.onError,
                      ),
                      icon: const Icon(Icons.stop_rounded),
                      label: const Text('Dừng & Lưu'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Nút Đánh dấu mốc quan trọng
                FilledButton.tonalIcon(
                  onPressed: () => _showBookmarkDialog(context),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Đánh dấu mốc quan trọng (Bookmark)'),
                ),
              ],

              if (recState.bookmarks.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'Mốc đánh dấu đã thêm (${recState.bookmarks.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: recState.bookmarks.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final bm = recState.bookmarks[idx];
                      return ListTile(
                        dense: true,
                        leading: Chip(
                          label: Text(
                            AppFormatters.formatDurationMs(bm.timestampMs),
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        title: Text(bm.note),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showBookmarkDialog(BuildContext context) async {
    final controller = TextEditingController();
    final currentTs = ref.read(recorderProvider).durationMs;
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Ghi chú tại ${AppFormatters.formatDurationMs(currentTs)}',
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 2,
          decoration: const InputDecoration(
            hintText: 'VD: Chốt ngân sách, Khách hàng yêu cầu thêm API...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Bỏ qua'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Lưu mốc'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (note != null && mounted) {
      ref.read(recorderProvider.notifier).addBookmark(note);
    }
  }

  Future<void> _confirmCancel(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hủy bản ghi hiện tại?'),
        content: const Text(
          'File ghi âm đang thu sẽ bị xóa và không thể khôi phục.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Tiếp tục ghi'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hủy bản ghi'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref.read(recorderProvider.notifier).cancelRecording();
    }
  }

  Future<void> _handleStopAndSave() async {
    final titleCtrl = TextEditingController(
      text: 'Cuộc họp ${AppFormatters.formatDateTime(DateTime.now())}',
    );

    final action = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        title: const Text('Lưu bản ghi cuộc họp'),
        content: TextField(
          controller: titleCtrl,
          decoration: const InputDecoration(
            labelText: 'Tiêu đề cuộc họp',
            hintText: 'Nhập tiêu đề (hoặc để AI tự đặt lại)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Quay lại'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('offline'),
            child: const Text('Lưu offline'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop('analyze'),
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: const Text('Lưu & Phân tích AI'),
          ),
        ],
      ),
    );

    final title = titleCtrl.text;
    titleCtrl.dispose();
    if (!mounted || action == null) return;

    final meeting = await ref
        .read(recorderProvider.notifier)
        .stopAndSaveMeeting(customTitle: title);

    if (!mounted || meeting == null) return;
    await _finishAfterSave(meeting, runAi: action == 'analyze');
  }

  Future<void> _handleImport() async {
    final meeting =
        await ref.read(recorderProvider.notifier).importAudioFile();
    if (!mounted || meeting == null) return;

    final runAi = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đã lưu file ghi âm'),
        content: Text(
          'Đã import "${meeting.title}" vào bộ nhớ máy. Bạn muốn gửi lên Gemini 2.5 Flash phân tích ngay không?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Để sau (Offline)'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: const Text('Phân tích AI ngay'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    await _finishAfterSave(meeting, runAi: runAi == true);
  }

  Future<void> _finishAfterSave(
    Meeting meeting, {
    required bool runAi,
  }) async {
    if (runAi) {
      unawaited(ref.read(recorderProvider.notifier).triggerAnalysis(meeting));
    }
    if (mounted) {
      context.push('/meeting/${meeting.id}');
    }
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.phase});

  final RecorderPhase phase;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    late final Color bg;
    late final Color fg;
    late final String label;
    late final IconData icon;

    switch (phase) {
      case RecorderPhase.idle:
        bg = scheme.surfaceContainerHighest;
        fg = scheme.onSurfaceVariant;
        label = 'Sẵn sàng ghi âm';
        icon = Icons.mic_none_rounded;
      case RecorderPhase.recording:
        bg = scheme.errorContainer;
        fg = scheme.onErrorContainer;
        label = 'Đang ghi âm';
        icon = Icons.fiber_manual_record_rounded;
      case RecorderPhase.paused:
        bg = scheme.tertiaryContainer;
        fg = scheme.onTertiaryContainer;
        label = 'Đang tạm dừng';
        icon = Icons.pause_circle_outline_rounded;
      case RecorderPhase.busy:
        bg = scheme.primaryContainer;
        fg = scheme.onPrimaryContainer;
        label = 'Đang lưu dữ liệu...';
        icon = Icons.hourglass_top_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: fg,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _WaveformView extends StatelessWidget {
  const _WaveformView({
    required this.samples,
    required this.isActive,
  });

  final List<double> samples;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: _WaveformPainter(
        samples: samples,
        activeColor: isActive ? scheme.error : scheme.primary,
        inactiveColor: scheme.outlineVariant.withAlpha(110),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.samples,
    required this.activeColor,
    required this.inactiveColor,
  });

  final List<double> samples;
  final Color activeColor;
  final Color inactiveColor;

  @override
  void paint(Canvas canvas, Size size) {
    const barCount = 44;
    final slotWidth = size.width / barCount;
    final barWidth = (slotWidth * 0.56).clamp(2.0, 6.0);
    final centerY = size.height / 2;

    final activePaint = Paint()
      ..color = activeColor
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barWidth;

    final idlePaint = Paint()
      ..color = inactiveColor
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barWidth;

    final offset = barCount - samples.length;
    for (var i = 0; i < barCount; i++) {
      final sampleIdx = i - offset;
      final amp = sampleIdx >= 0 && sampleIdx < samples.length
          ? samples[sampleIdx].clamp(0.06, 1.0)
          : 0.08;
      final halfHeight = (size.height * 0.44) * amp;
      final x = i * slotWidth + slotWidth / 2;
      canvas.drawLine(
        Offset(x, centerY - halfHeight),
        Offset(x, centerY + halfHeight),
        sampleIdx >= 0 ? activePaint : idlePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.samples != samples ||
        oldDelegate.activeColor != activeColor;
  }
}
