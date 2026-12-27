import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../domain/models/topic_progress.dart';
import '../../domain/models/video_topic.dart';
import '../../services/app_update_service.dart';
import '../common/hold_to_open_button.dart';
import '../common/message_view.dart';
import '../common/stars_row.dart';
import '../common/topic_icon.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppUpdateService.checkAndPrompt(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(topicsProvider);
    // Tiến độ lỗi/đang tải thì coi như chưa có, không chặn danh sách chủ đề.
    final progress =
        ref.watch(allProgressProvider).asData?.value ??
        const <String, TopicProgress>{};

    // Không hiện catalog.issues cho bé; chỉ phụ huynh xem ở Góc phụ huynh.
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const _HomeHeader(),
            Expanded(
              child: catalog.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(strokeWidth: 6),
                ),
                error: (e, _) {
                  debugPrint('Lỗi tải chủ đề: $e');
                  return MessageView(
                    title: 'Ôi, có lỗi rồi!',
                    message: 'Momo chưa mở được các chủ đề. Bé thử lại nhé.',
                    actions: [
                      FilledButton.icon(
                        onPressed: () => ref.invalidate(topicsProvider),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Thử lại'),
                      ),
                    ],
                  );
                },
                data: (data) {
                  if (data.topics.isEmpty) return const _EmptyHome();
                  return _TopicGrid(topics: data.topics, progress: progress);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Bé Vui Tiếng Anh',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          HoldToOpenButton(onCompleted: () => context.push('/parent')),
        ],
      ),
    );
  }
}

class _EmptyHome extends StatelessWidget {
  const _EmptyHome();

  @override
  Widget build(BuildContext context) {
    return const MessageView(
      title: 'Nhờ bố mẹ nạp chủ đề nhé!',
      message:
          'Bố mẹ nhấn giữ nút ổ khóa ở góc phải 3 giây để vào '
          'Góc phụ huynh, rồi nạp chủ đề mới cho bé.',
      momoAsset: 'assets/images/common/momo_wave.png',
    );
  }
}

class _TopicGrid extends StatelessWidget {
  const _TopicGrid({required this.topics, required this.progress});

  final List<VideoTopic> topics;
  final Map<String, TopicProgress> progress;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisExtent: 220,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
      ),
      itemCount: topics.length,
      itemBuilder: (context, i) {
        final t = topics[i];
        return TopicCard(
          topic: t,
          progress: progress[t.id] ?? TopicProgress.empty,
          onTap: () => context.push('/topic/${Uri.encodeComponent(t.id)}'),
        );
      },
    );
  }
}

class TopicCard extends StatelessWidget {
  const TopicCard({
    super.key,
    required this.topic,
    required this.progress,
    required this.onTap,
  });

  final VideoTopic topic;
  final TopicProgress progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      label: '${topic.titleEn}, ${topic.titleVi}',
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        elevation: 2,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Expanded(
                  child: Center(child: TopicIcon(topic: topic)),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    topic.titleEn,
                    maxLines: 1,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (topic.titleVi.isNotEmpty)
                  Text(
                    topic.titleVi,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    StarsRow(stars: progress.bestStars),
                    if (progress.videoWatched) const WatchedBadge(),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
