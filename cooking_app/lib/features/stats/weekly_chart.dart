import 'package:flutter/material.dart';

import '../../models/cooking_stats.dart';

/// Biểu đồ cột 8 tuần (số lần nấu mỗi tuần), vẽ bằng widget thuần: không dùng
/// gói biểu đồ (DEV_RULES §11.7). Cột tuần hiện tại tô đậm.
class WeeklyChart extends StatelessWidget {
  const WeeklyChart({super.key, required this.weeks});

  final List<WeekBar> weeks;

  static const double _barAreaHeight = 120;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var max = 0;
    for (final w in weeks) {
      if (w.count > max) max = w.count;
    }
    final total = weeks.fold<int>(0, (a, w) => a + w.count);
    return Semantics(
      label: 'Biểu đồ số lần nấu 8 tuần gần nhất, tổng $total lần',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final w in weeks)
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${w.count}', style: theme.textTheme.labelMedium),
                  const SizedBox(height: 2),
                  SizedBox(
                    height: _barAreaHeight,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        widthFactor: 0.6,
                        // Tuần 0 lần vẫn có vạch mỏng để thấy cột.
                        heightFactor: max == 0
                            ? 0.02
                            : (w.count / max).clamp(0.02, 1.0),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: w.isCurrent
                                ? theme.colorScheme.primary
                                : theme.colorScheme.primary.withValues(
                                    alpha: 0.35,
                                  ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    w.label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: w.isCurrent ? FontWeight.w700 : null,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
