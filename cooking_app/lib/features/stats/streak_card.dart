import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/stats_providers.dart';

/// Thẻ streak ở Home ("🔥 3 ngày liên tiếp"); chạm để mở Thống kê. Ẩn khi chưa
/// tính được hoặc chưa từng nấu.
class StreakCard extends ConsumerWidget {
  const StreakCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(cookingStatsProvider).value;
    if (stats == null || stats.totalCooks == 0) {
      return const SizedBox.shrink();
    }
    final streak = stats.currentStreak;
    final String title;
    final String subtitle;
    if (streak == 0) {
      title = 'Bắt đầu chuỗi mới';
      subtitle = 'Nấu một món hôm nay để mở lại chuỗi ngày nấu ăn.';
    } else {
      title = '🔥 $streak ngày liên tiếp';
      subtitle = stats.cookedToday
          ? 'Hôm nay bạn đã nấu rồi, tuyệt vời!'
          : 'Hôm nay chưa nấu: nấu một món để giữ chuỗi nhé.';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/stats'),
        ),
      ),
    );
  }
}
