import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Hàng 3 ngôi sao, sáng [stars] ngôi.
class StarsRow extends StatelessWidget {
  const StarsRow({super.key, required this.stars, this.size = 22});

  final int stars;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lit = stars.clamp(0, 3);
    return Semantics(
      label: '$lit trên 3 sao',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Icon(
              i < lit ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size,
              color: i < lit
                  ? AppColors.yellow
                  : scheme.outline.withValues(alpha: 0.7),
            ),
        ],
      ),
    );
  }
}

/// Nhãn "Đã xem video" (icon mắt xanh).
class WatchedBadge extends StatelessWidget {
  const WatchedBadge({super.key, this.size = 22, this.showLabel = false});

  final double size;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đã xem video',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.visibility_rounded, size: size, color: AppColors.teal),
          if (showLabel) ...[
            const SizedBox(width: 4),
            Text(
              'Đã xem video',
              style: TextStyle(
                color: AppColors.teal,
                fontWeight: FontWeight.w700,
                fontSize: size * 0.75,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
