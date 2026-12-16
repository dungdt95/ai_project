import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/models/topic_progress.dart';
import '../../domain/models/video_topic.dart';
import '../common/stars_row.dart';
import '../common/topic_icon.dart';

/// Tab "Tiến độ": mỗi chủ đề một thẻ (video, sao, sticker).
class ProgressTab extends ConsumerWidget {
  const ProgressTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(topicsProvider);
    final progress = ref.watch(allProgressProvider);
    return catalog.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) {
        debugPrint('Lỗi tải chủ đề: $e');
        return _ErrorView(
          message: 'Chưa tải được danh sách chủ đề.',
          onRetry: () => ref.invalidate(topicsProvider),
        );
      },
      data: (data) {
        if (data.topics.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Chưa có chủ đề nào. Hãy nạp chủ đề ở tab "Chủ đề".',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return progress.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) {
            debugPrint('Lỗi tải tiến độ: $e');
            return _ErrorView(
              message: 'Chưa tải được tiến độ của bé.',
              onRetry: () => ref.invalidate(allProgressProvider),
            );
          },
          data: (map) => ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: data.topics.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final t = data.topics[i];
              return _ProgressCard(
                topic: t,
                progress: map[t.id] ?? TopicProgress.empty,
              );
            },
          ),
        );
      },
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressCard extends ConsumerWidget {
  const _ProgressCard({required this.topic, required this.progress});

  final VideoTopic topic;
  final TopicProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final resolver = ref.watch(mediaResolverProvider);
    final unlocked = topic.stickers
        .where(progress.unlockedStickers.contains)
        .toList();
    final fromPack = topic.origin == TopicOrigin.pack;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 48,
              height: 48,
              child: TopicIcon(topic: topic, size: 48),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    topic.titleVi.isEmpty
                        ? topic.titleEn
                        : '${topic.titleEn} - ${topic.titleVi}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    fromPack ? 'Đã nạp' : 'Có sẵn',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        progress.videoWatched
                            ? 'Đã xem video'
                            : 'Chưa xem video',
                      ),
                      StarsRow(stars: progress.bestStars),
                      Text(
                        'Sticker ${unlocked.length}/${topic.stickers.length}',
                      ),
                    ],
                  ),
                  if (unlocked.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final s in unlocked)
                          _StickerThumb(
                            image: resolver.imageProvider(
                              resolver.tryResolve(topic, s),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StickerThumb extends StatelessWidget {
  const _StickerThumb({required this.image});

  final ImageProvider? image;

  @override
  Widget build(BuildContext context) {
    const fallback = Icon(Icons.emoji_emotions_rounded, size: 32);
    final img = image;
    if (img == null) {
      return const SizedBox(width: 32, height: 32, child: fallback);
    }
    return Image(
      image: img,
      width: 32,
      height: 32,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) =>
          const SizedBox(width: 32, height: 32, child: fallback),
    );
  }
}
