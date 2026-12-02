import 'package:flutter/material.dart';

/// Huy hiệu combo `🔥 x10` ở góc phiên ôn/quiz/bài tập (M6.3). Chỉ hiện từ combo 2 trở lên.
class ComboBadge extends StatelessWidget {
  const ComboBadge({super.key, required this.combo});

  final int combo;

  @override
  Widget build(BuildContext context) {
    if (combo < 2) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(Icons.local_fire_department, size: 18, color: scheme.onTertiaryContainer),
            Text(
              'x$combo',
              key: const ValueKey('combo_badge'),
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(color: scheme.onTertiaryContainer, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}
