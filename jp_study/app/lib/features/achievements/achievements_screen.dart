import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m11_providers.dart';
import '../../data/achievements/achievement_service.dart';
import 'achievement_notifier.dart';

/// Biểu tượng theo id huy hiệu (giữ trong tầng UI để `data/` không phụ thuộc Flutter).
IconData achievementIcon(String id) => switch (id) {
  'streak_7' => Icons.local_fire_department,
  'long_term_100' => Icons.psychology,
  'kanji_wall_full' => Icons.apps,
  'strict_pass' => Icons.verified,
  'listening_80' => Icons.hearing,
  'boss_5' => Icons.shield,
  'conj_20' => Icons.swap_horiz,
  _ => Icons.emoji_events,
};

/// Màn "Huy hiệu": đã mở (kèm ngày) và chưa mở (kèm tiến độ x/y).
class AchievementsScreen extends ConsumerStatefulWidget {
  const AchievementsScreen({super.key});

  @override
  ConsumerState<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends ConsumerState<AchievementsScreen> {
  @override
  void initState() {
    super.initState();
    // Dữ liệu cũ có thể đã đủ điều kiện từ trước: kiểm và báo ngay khi mở màn.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkAchievements(ref, context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(achievementStatusesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Huy hiệu')),
      body: list.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Không tải được huy hiệu: $e')),
        data: (items) {
          final done = items.where((s) => s.isUnlocked).length;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Đã mở $done/${items.length} huy hiệu',
                key: const ValueKey('achievement_summary'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              for (final s in items) _AchievementTile(status: s),
            ],
          );
        },
      ),
    );
  }
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({required this.status});

  final AchievementStatus status;

  static String _date(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toLocal();
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final def = status.def;
    final unlocked = status.isUnlocked;
    final p = status.progress;
    return Card(
      key: ValueKey('achievement_${def.id}'),
      color: unlocked ? scheme.primaryContainer : null,
      child: ListTile(
        leading: Icon(
          unlocked ? achievementIcon(def.id) : Icons.lock_outline,
          color: unlocked ? scheme.primary : scheme.outline,
          size: 32,
        ),
        title: Text(def.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(def.description),
            const SizedBox(height: 6),
            if (unlocked)
              Text('Đã mở ngày ${_date(status.unlockedAt!)}', key: ValueKey('achievement_state_${def.id}'))
            else ...[
              LinearProgressIndicator(value: p.fraction),
              const SizedBox(height: 2),
              Text('${p.current}/${p.target}', key: ValueKey('achievement_state_${def.id}')),
            ],
          ],
        ),
      ),
    );
  }
}
