import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/study_providers.dart';
import '../../../data/srs/review_service.dart';

/// Hàng "Học nhanh" (M6.7): Học nhanh 3 phút, Kanji 60s, Chia thể 60s, Bức tường Kanji (M9.7),
/// Nghe rảnh tay, Huy hiệu (M11; không còn ô "Sắp có") và Chat ôn tập (M12).
class QuickActionsRow extends ConsumerWidget {
  const QuickActionsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(reviewQueueProvider(ReviewTypeFilter.all)).asData?.value;
    final hasCards = queue != null && (queue.due.isNotEmpty || queue.fresh.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text('Học nhanh', style: Theme.of(context).textTheme.titleSmall),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                key: const ValueKey('home_quick3'),
                avatar: const Icon(Icons.timer_outlined, size: 18),
                label: const Text('Học nhanh 3 phút'),
                onPressed: hasCards ? () => context.push(Routes.reviewSession(quick: true)) : null,
              ),
              ActionChip(
                key: const ValueKey('home_kanji60'),
                avatar: const Icon(Icons.grid_view, size: 18),
                label: const Text('Kanji 60s'),
                onPressed: () => context.push(Routes.speedMatch),
              ),
              ActionChip(
                key: const ValueKey('home_conj60'),
                avatar: const Icon(Icons.swap_horiz, size: 18),
                label: const Text('Chia thể 60s'),
                onPressed: () => context.push(Routes.conjBlitz),
              ),
              ActionChip(
                key: const ValueKey('home_kanji_wall'),
                avatar: const Icon(Icons.apps, size: 18),
                label: const Text('Bức tường Kanji'),
                onPressed: () => context.push(Routes.kanjiWall()),
              ),
              ActionChip(
                key: const ValueKey('home_hands_free'),
                avatar: const Icon(Icons.headphones, size: 18),
                label: const Text('Nghe rảnh tay'),
                onPressed: () => context.push(Routes.commute),
              ),
              ActionChip(
                key: const ValueKey('home_achievements'),
                avatar: const Icon(Icons.emoji_events_outlined, size: 18),
                label: const Text('Huy hiệu'),
                onPressed: () => context.push(Routes.achievements),
              ),
              ActionChip(
                key: const ValueKey('home_chat'),
                avatar: const Icon(Icons.support_agent, size: 18),
                label: const Text('Chat ôn tập'),
                onPressed: () => context.push(Routes.chat),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
