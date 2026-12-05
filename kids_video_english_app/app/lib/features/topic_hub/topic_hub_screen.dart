import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/models/quiz_models.dart';
import '../../domain/models/topic_progress.dart';
import '../../domain/models/video_topic.dart';
import '../common/message_view.dart';
import '../common/stars_row.dart';
import '../common/topic_icon.dart';

class TopicHubScreen extends ConsumerWidget {
  const TopicHubScreen({super.key, required this.topicId});

  final String topicId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(topicsProvider);
    final progress =
        ref.watch(allProgressProvider).asData?.value ??
        const <String, TopicProgress>{};

    return Scaffold(
      body: SafeArea(
        child: catalog.when(
          loading: () =>
              const Center(child: CircularProgressIndicator(strokeWidth: 6)),
          error: (e, _) {
            debugPrint('Lỗi tải chủ đề: $e');
            return MessageView(
              title: 'Ôi, có lỗi rồi!',
              message: 'Momo chưa mở được chủ đề này.',
              actions: [
                FilledButton.icon(
                  onPressed: () => ref.invalidate(topicsProvider),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Thử lại'),
                ),
                const _HomeButton(),
              ],
            );
          },
          data: (data) {
            final topic = data.topics.where((t) => t.id == topicId).firstOrNull;
            if (topic == null) {
              return const MessageView(
                title: 'Không tìm thấy chủ đề',
                message: 'Chủ đề này không còn nữa. Mình về trang chủ nhé!',
                actions: [_HomeButton()],
              );
            }
            return _HubBody(
              topic: topic,
              progress: progress[topic.id] ?? TopicProgress.empty,
            );
          },
        ),
      ),
    );
  }
}

class _HomeButton extends StatelessWidget {
  const _HomeButton();

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: () => context.go('/'),
    icon: const Icon(Icons.home_rounded),
    label: const Text('Về trang chủ'),
  );
}

class _GameChoice {
  const _GameChoice(this.type, this.label, this.icon, this.color);
  final GameType type;
  final String label;
  final IconData icon;
  final Color color;
}

const _games = [
  _GameChoice(
    GameType.tapFind,
    'Nghe & Chạm',
    Icons.hearing_rounded,
    AppColors.teal,
  ),
  _GameChoice(
    GameType.balloonPop,
    'Đập Bóng Bay',
    Icons.bubble_chart_rounded,
    AppColors.pink,
  ),
  _GameChoice(
    GameType.feedMomo,
    'Cho Momo Ăn',
    Icons.restaurant_rounded,
    AppColors.orange,
  ),
  _GameChoice(
    GameType.memoryMatch,
    'Lật Thẻ Nhớ',
    Icons.style_rounded,
    Colors.purple,
  ),
];

class _HubBody extends StatelessWidget {
  const _HubBody({required this.topic, required this.progress});

  final VideoTopic topic;
  final TopicProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final id = Uri.encodeComponent(topic.id);
    final video = _BigButton(
      key: const Key('hub_video'),
      label: 'Xem Video',
      icon: Icons.play_circle_fill_rounded,
      color: AppColors.teal,
      onTap: () => context.push('/topic/$id/video'),
    );
    final play = _BigButton(
      key: const Key('hub_play'),
      label: 'Chơi Game',
      icon: Icons.sports_esports_rounded,
      color: AppColors.orange,
      onTap: () => context.push('/topic/$id/play'),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth > 520;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  FilledButton.tonalIcon(
                    key: const Key('hub_back'),
                    onPressed: () =>
                        context.canPop() ? context.pop() : context.go('/'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(96, 64),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 32),
                    label: const Text('Về'),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 56,
                    height: 56,
                    child: TopicIcon(topic: topic, size: 56),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          topic.titleEn,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (topic.titleVi.isNotEmpty)
                          Text(
                            topic.titleVi,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StarsRow(stars: progress.bestStars, size: 32),
                  if (progress.videoWatched)
                    const WatchedBadge(size: 28, showLabel: true),
                ],
              ),
              const SizedBox(height: 16),
              if (wide)
                Row(
                  children: [
                    Expanded(child: video),
                    const SizedBox(width: 16),
                    Expanded(child: play),
                  ],
                )
              else ...[
                video,
                const SizedBox(height: 16),
                play,
              ],
              const SizedBox(height: 20),
              Text(
                'Chơi từng game',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < _games.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: _GameTile(
                        game: _games[i],
                        onTap: () => context.push(
                          '/topic/$id/play?game=${_games[i].type.name}',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(32),
        elevation: 3,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 130),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 56, color: Colors.white),
                  const SizedBox(width: 12),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GameTile extends StatelessWidget {
  const _GameTile({required this.game, required this.onTap});

  final _GameChoice game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: game.label,
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        elevation: 1,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('game_${game.type.name}'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 104),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(game.icon, size: 36, color: game.color),
                  const SizedBox(height: 6),
                  Text(
                    game.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
