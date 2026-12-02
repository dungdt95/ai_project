import 'package:flutter/material.dart';

/// Màn kết quả dùng chung cho trò chơi (Ghép 60 s, Chia thể 60 s, Boss): điểm lớn, huy hiệu "Kỷ lục mới!",
/// các dòng chi tiết và nút hành động. Hiệu ứng chúc mừng nhẹ bằng animation có sẵn (không thêm package).
class GameResultView extends StatelessWidget {
  const GameResultView({
    super.key,
    required this.title,
    required this.scoreText,
    required this.details,
    this.isNewRecord = false,
    this.bestText,
    this.celebrate = true,
    this.actions = const [],
  });

  final String title, scoreText;
  final List<String> details;
  final bool isNewRecord, celebrate;

  /// Vd `Kỷ lục cũ: 12`; null = ẩn.
  final String? bestText;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: celebrate ? const Duration(milliseconds: 600) : Duration.zero,
          curve: Curves.easeOutBack,
          builder: (context, t, child) => Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.8 + 0.2 * t, child: child),
          ),
          child: Column(
            key: const ValueKey('game_result'),
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Icon(isNewRecord ? Icons.military_tech : Icons.emoji_events, size: 64, color: scheme.primary),
              Text(title, style: text.titleLarge, textAlign: TextAlign.center),
              Text(scoreText, key: const ValueKey('game_score'), style: text.displaySmall),
              if (isNewRecord)
                DecoratedBox(
                  decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: Text(
                      'Kỷ lục mới!',
                      key: const ValueKey('game_new_record'),
                      style: text.titleMedium?.copyWith(color: scheme.onTertiaryContainer, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              if (bestText != null) Text(bestText!, key: const ValueKey('game_best'), style: text.bodyMedium),
              for (final d in details) Text(d, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              ...actions,
            ],
          ),
        ),
      ),
    );
  }
}
