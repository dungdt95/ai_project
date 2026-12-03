import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/skill_providers.dart';
import '../../models/skill.dart';
import '../shared_states.dart';

/// Tab con "Lộ trình học": các cấp, % tiến độ, kỹ năng. Khoá mềm: mở được mọi bài.
class SkillTreeTab extends ConsumerWidget {
  const SkillTreeTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(skillContentProvider);
    final progress = ref.watch(skillProgressProvider);
    return content.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: 'Không tải được lộ trình học.',
        onRetry: () => ref.invalidate(skillContentProvider),
      ),
      data: (c) => progress.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: 'Không tải được tiến độ học.',
          onRetry: () => ref.invalidate(skillProgressProvider),
        ),
        data: (done) {
          final doneIds = done.keys.toSet();
          final next = c.nextSkill(doneIds);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              for (final level in c.levels)
                _LevelSection(
                  level: level,
                  skills: c.skillsOfLevel(level.id),
                  done: doneIds,
                  nextId: next?.id,
                  progress: c.levelProgress(level.id, doneIds),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _LevelSection extends StatelessWidget {
  const _LevelSection({
    required this.level,
    required this.skills,
    required this.done,
    required this.nextId,
    required this.progress,
  });

  final SkillLevel level;
  final List<Skill> skills;
  final Set<String> done;
  final String? nextId;
  final LevelProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            level.title,
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        if (progress.isComplete)
                          const Icon(Icons.emoji_events, color: Colors.amber),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(level.description, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: LinearProgressIndicator(
                            value: progress.fraction,
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${progress.done}/${progress.total} · ${progress.percent}%',
                          style: theme.textTheme.labelLarge,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              for (final s in skills)
                _SkillTile(
                  skill: s,
                  completed: done.contains(s.id),
                  recommended: s.id == nextId,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SkillTile extends StatelessWidget {
  const _SkillTile({
    required this.skill,
    required this.completed,
    required this.recommended,
  });

  final Skill skill;
  final bool completed;
  final bool recommended;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(
        completed ? Icons.check_circle : Icons.radio_button_unchecked,
        color: completed ? Colors.green : scheme.outline,
      ),
      title: Text(skill.title),
      subtitle: Text(
        '${skill.estimatedMinutes} phút · ${skill.summary}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: recommended
          ? Chip(
              label: const Text('Học tiếp'),
              backgroundColor: scheme.primaryContainer,
              visualDensity: VisualDensity.compact,
            )
          : const Icon(Icons.chevron_right),
      onTap: () => context.push('/learn/${skill.id}'),
    );
  }
}
