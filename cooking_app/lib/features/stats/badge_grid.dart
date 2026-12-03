import 'package:flutter/material.dart';

import '../../models/achievement_badges.dart';

/// Lưới huy hiệu: chưa đạt thì mờ và hiện tiến độ ("4/7 ngày").
class BadgeGrid extends StatelessWidget {
  const BadgeGrid({super.key, required this.badges});

  final List<BadgeStatus> badges;

  static IconData iconFor(String id) => switch (id) {
    'first-cook' => Icons.restaurant,
    'streak-3' => Icons.local_fire_department_outlined,
    'streak-7' => Icons.local_fire_department,
    'streak-30' => Icons.whatshot,
    'dishes-10' => Icons.set_meal_outlined,
    'dishes-25' => Icons.workspace_premium_outlined,
    'level-1' => Icons.looks_one_outlined,
    'level-2' => Icons.looks_two_outlined,
    'level-3' => Icons.looks_3_outlined,
    'journal-10' => Icons.menu_book_outlined,
    'planner' => Icons.event_note_outlined,
    _ => Icons.emoji_events_outlined,
  };

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 0.85,
      children: [for (final b in badges) _BadgeTile(badge: b)],
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge});

  final BadgeStatus badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final earned = badge.earned;
    return Semantics(
      label:
          '${badge.name}, ${earned ? 'đã đạt' : 'chưa đạt, ${badge.progressLabel}'}',
      child: Opacity(
        opacity: earned ? 1 : 0.5,
        child: Card(
          color: earned ? theme.colorScheme.primaryContainer : null,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(BadgeGrid.iconFor(badge.id), size: 32),
                const SizedBox(height: 4),
                Text(
                  badge.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  earned ? 'Đã đạt' : badge.progressLabel,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
