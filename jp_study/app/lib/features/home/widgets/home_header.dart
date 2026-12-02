import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/m6_providers.dart';
import '../../../app/providers.dart';
import '../../../data/habit/habit_calculator.dart';
import 'daily_goal_ring.dart';

/// Đầu Home: lời chào theo buổi, chuỗi ngày, băng bảo vệ, vòng tròn mục tiêu ngày (M6.7).
class HomeHeader extends ConsumerWidget {
  const HomeHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habit = ref.watch(habitSnapshotProvider).asData?.value;
    final hour = ref.watch(appEnvProvider).clock.now().toLocal().hour;
    final text = Theme.of(context).textTheme;
    final goal = habit?.goal ?? ref.watch(settingsProvider).dailyCardGoal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(greetingForHour(hour), key: const ValueKey('home_greeting'), style: text.titleLarge),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _Chip(
                      icon: Icons.local_fire_department,
                      label: '${habit?.currentStreak ?? 0} ngày',
                      valueKey: 'home_streak',
                    ),
                    _Chip(icon: Icons.ac_unit, label: 'x${habit?.freezes ?? 0}', valueKey: 'home_freezes'),
                  ],
                ),
                Text('Mục tiêu hôm nay: $goal lượt ôn', style: text.bodySmall),
              ],
            ),
          ),
          DailyGoalRing(key: const ValueKey('home_goal_ring'), count: habit?.todayCount ?? 0, goal: goal),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.valueKey});

  final IconData icon;
  final String label, valueKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(icon, size: 18, color: scheme.onSecondaryContainer),
            Text(
              label,
              key: ValueKey(valueKey),
              style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onSecondaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}
