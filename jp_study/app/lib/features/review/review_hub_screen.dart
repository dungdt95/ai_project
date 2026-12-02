import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/study_providers.dart';
import '../../data/content/study_models.dart';
import '../../data/srs/review_service.dart';

/// Cửa vào Ôn tập: số thẻ đến hạn/thẻ mới hôm nay, lọc loại, bắt đầu ôn hoặc vào Cram Mode.
class ReviewHubScreen extends ConsumerStatefulWidget {
  const ReviewHubScreen({super.key});

  @override
  ConsumerState<ReviewHubScreen> createState() => _ReviewHubScreenState();
}

class _ReviewHubScreenState extends ConsumerState<ReviewHubScreen> {
  ReviewTypeFilter _filter = ReviewTypeFilter.all;

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(reviewQueueProvider(_filter));
    final due = queue.asData?.value.due.length ?? 0;
    final fresh = queue.asData?.value.fresh.length ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Ôn tập')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<ReviewTypeFilter>(
            key: const ValueKey('review_filter'),
            segments: [for (final f in ReviewTypeFilter.values) ButtonSegment(value: f, label: Text(f.label))],
            selected: {_filter},
            onSelectionChanged: (v) => setState(() => _filter = v.single),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$due thẻ đến hạn',
                    key: const ValueKey('hub_due'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text('$fresh thẻ mới hôm nay', key: const ValueKey('hub_new')),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('hub_start'),
            onPressed: due + fresh == 0 ? null : () => context.push(Routes.reviewSession(filter: _filter)),
            child: const Text('Bắt đầu ôn tập'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const ValueKey('hub_cram'),
            onPressed: () => context.push(Routes.cram),
            child: const Text('Ôn tự do (Cram) theo bài / gói'),
          ),
        ],
      ),
    );
  }
}

final _cramLessonsProvider = FutureProvider.autoDispose<List<LessonSummary>>((ref) {
  ref.watch(installedPacksProvider);
  return ref.watch(contentRepositoryProvider).lessons();
});

/// Chọn bài/gói cho Cram Mode.
class CramPickerScreen extends ConsumerWidget {
  const CramPickerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessons = ref.watch(_cramLessonsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Ôn tự do (Cram)')),
      body: lessons.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Không tải được danh sách bài: $e')),
        data: (list) {
          if (list.isEmpty) return const Center(child: Text('Chưa có gói nội dung nào đang bật.'));
          final packs = {for (final l in list) l.pack.packId: l.pack};
          return ListView(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Ôn các thẻ đã thêm, bất kể đến hạn hay chưa. Không làm thay đổi lịch ôn.'),
              ),
              for (final p in packs.values) ...[
                ListTile(
                  key: ValueKey('cram_pack_${p.packId}'),
                  leading: const Icon(Icons.inventory_2_outlined),
                  title: Text('Cả gói: ${p.name}'),
                  onTap: () => context.push(Routes.reviewSession(cram: true, packId: p.packId)),
                ),
                for (final l in list.where((l) => l.pack.packId == p.packId))
                  ListTile(
                    key: ValueKey('cram_lesson_${l.lesson.uid}'),
                    contentPadding: const EdgeInsets.only(left: 40, right: 16),
                    title: Text(l.lesson.title),
                    onTap: () => context.push(Routes.reviewSession(cram: true, lessonUid: l.lesson.uid)),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
