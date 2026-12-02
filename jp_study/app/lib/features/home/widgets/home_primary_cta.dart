import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/m6_providers.dart';
import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../app/study_providers.dart';
import '../../../data/srs/review_service.dart';
import '../../../data/srs/session_planner.dart';

/// Nút hành động chính duy nhất của Home (M6.7): "Tiếp tục ôn (x thẻ) · ~y phút"; hết thẻ thì "Học bài mới".
class HomePrimaryCta extends ConsumerWidget {
  const HomePrimaryCta({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(reviewQueueProvider(ReviewTypeFilter.all)).asData?.value;
    final chunk = ref.watch(settingsProvider.select((s) => s.sessionChunkSize));
    final cardMs = ref.watch(cardDurationProvider).asData?.value ?? defaultCardDurationMs;
    final total = queue == null ? 0 : queue.due.length + queue.fresh.length;
    final sessionCards = total < chunk ? total : chunk;
    final sessions = sessionCount(total, chunk);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        spacing: 6,
        children: [
          SizedBox(
            width: double.infinity,
            child: total == 0
                ? FilledButton.icon(
                    key: const ValueKey('home_cta_learn'),
                    onPressed: () => context.push(Routes.learn),
                    icon: const Icon(Icons.menu_book_outlined),
                    label: const Text('Học bài mới'),
                  )
                : FilledButton.icon(
                    key: const ValueKey('home_cta_review'),
                    onPressed: () => context.push(Routes.reviewSession()),
                    icon: const Icon(Icons.play_arrow),
                    label: Text('Tiếp tục ôn ($sessionCards thẻ) · ~${estimateMinutes(sessionCards, cardMs)} phút'),
                  ),
          ),
          if (total > sessionCountThreshold)
            Text(
              'Phiên 1/$sessions · mỗi phiên tối đa $chunk thẻ',
              key: const ValueKey('home_session_hint'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}
