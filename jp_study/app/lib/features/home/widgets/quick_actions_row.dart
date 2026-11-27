import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/study_providers.dart';
import '../../../data/srs/review_service.dart';

/// Hàng "Học nhanh" (M6.7): Học nhanh 3 phút, Kanji 60s, Chia thể 60s, Bức tường Kanji dùng được (M9.7);
/// riêng "Nghe rảnh tay" còn "Sắp có" tới M11.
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
              const _SoonChip(keyName: 'soon_hands_free', icon: Icons.headphones, label: 'Nghe rảnh tay'),
            ],
          ),
        ],
      ),
    );
  }
}

class _SoonChip extends StatelessWidget {
  const _SoonChip({required this.keyName, required this.icon, required this.label});

  final String keyName, label;
  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      ActionChip(key: ValueKey(keyName), avatar: Icon(icon, size: 18), label: Text('$label · Sắp có'), onPressed: null);
}
