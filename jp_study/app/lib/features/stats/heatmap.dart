import 'package:flutter/material.dart';

import '../../data/stats/stats_calculator.dart';

/// Heatmap số lượt ôn theo ngày: mỗi cột là một tuần (T2 → CN), màu đậm dần theo số lượt.
class ReviewHeatmap extends StatelessWidget {
  const ReviewHeatmap({super.key, required this.weeks});

  final List<List<HeatCell?>> weeks;

  static const _cell = 14.0;
  static const _gap = 3.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color colorOf(int level) => level == 0
        ? scheme.surfaceContainerHighest
        : Color.alphaBlend(scheme.primary.withValues(alpha: 0.2 + 0.2 * level), scheme.surface);
    return SingleChildScrollView(
      key: const ValueKey('heatmap'),
      scrollDirection: Axis.horizontal,
      reverse: true, // luôn thấy tuần mới nhất
      child: Row(
        children: [
          for (final week in weeks)
            Padding(
              padding: const EdgeInsets.only(right: _gap),
              child: Column(
                children: [
                  for (final c in week)
                    Padding(
                      padding: const EdgeInsets.only(bottom: _gap),
                      child: c == null
                          ? const SizedBox(width: _cell, height: _cell)
                          : Tooltip(
                              message: '${c.date.day}/${c.date.month}/${c.date.year}: ${c.count} lượt',
                              child: Container(
                                width: _cell,
                                height: _cell,
                                decoration: BoxDecoration(
                                  color: colorOf(c.level),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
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
