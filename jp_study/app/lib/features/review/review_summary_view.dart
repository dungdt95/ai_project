import 'package:flutter/material.dart';

import '../../data/srs/session_summary.dart';

/// Màn tổng kết phiên ôn (M6.4): số thẻ, % nhớ, combo cao nhất, thời gian, tiến độ mục tiêu ngày.
class ReviewSummaryView extends StatelessWidget {
  const ReviewSummaryView({
    super.key,
    required this.summary,
    required this.cram,
    this.goalText,
    this.hasMore = false,
    this.onContinue,
  });

  final SessionSummary summary;
  final bool cram;

  /// Vd `18 → 30/30 ✓`; null = không hiện.
  final String? goalText;

  /// Còn thẻ để ôn ở phiên sau (chỉ ôn thật, không Cram).
  final bool hasMore;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final percent = summary.rememberedPercent;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutBack,
          builder: (context, t, child) => Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.8 + 0.2 * t, child: child),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.emoji_events, size: 64, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              Text(
                cram ? 'Xong! Đã xem lại ${summary.reviewed} lượt.' : 'Xong! Đã ôn ${summary.reviewed} lượt thẻ.',
                key: const ValueKey('review_summary'),
                style: text.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Row(
                spacing: 8,
                children: [
                  _Tile(label: 'Nhớ', value: percent == null ? '—' : '$percent%', valueKey: 'summary_percent'),
                  _Tile(label: 'Combo cao nhất', value: 'x${summary.maxCombo}', valueKey: 'summary_combo'),
                  _Tile(label: 'Thời gian', value: formatDuration(summary.durationMs), valueKey: 'summary_time'),
                ],
              ),
              if (goalText != null) ...[
                const SizedBox(height: 16),
                Text('Mục tiêu hôm nay: $goalText', key: const ValueKey('summary_goal'), style: text.titleMedium),
              ],
              if (hasMore && onContinue != null) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const ValueKey('summary_continue'),
                  onPressed: onContinue,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Ôn tiếp phiên sau'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, required this.valueKey});

  final String label, value, valueKey;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Text(value, key: ValueKey(valueKey), style: text.titleLarge),
              const SizedBox(height: 4),
              Text(label, style: text.labelSmall, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
