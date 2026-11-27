import 'package:flutter/material.dart';

/// Vòng tròn tiến độ mục tiêu ngày: `18/30` ở giữa, đổi dấu ✓ khi đạt.
class DailyGoalRing extends StatelessWidget {
  const DailyGoalRing({super.key, required this.count, required this.goal, this.size = 72});

  final int count, goal;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reached = goal > 0 && count >= goal;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: goal <= 0 ? 0 : (count / goal).clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOut,
              builder: (_, v, _) => CircularProgressIndicator(
                value: v,
                strokeWidth: 7,
                backgroundColor: scheme.surfaceContainerHighest,
                color: reached ? scheme.tertiary : scheme.primary,
              ),
            ),
          ),
          Text(
            reached ? '✓' : '$count/$goal',
            key: const ValueKey('goal_ring_text'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ],
      ),
    );
  }
}
