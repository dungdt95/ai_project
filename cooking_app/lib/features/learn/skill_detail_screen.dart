import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/time_format.dart';
import '../../data/providers.dart';
import '../../data/skill_providers.dart';
import '../../data/tip_providers.dart';
import '../../models/skill.dart';
import '../shared_states.dart';

/// Chi tiết một bài học (`/learn/:skillId`).
class SkillDetailScreen extends ConsumerWidget {
  const SkillDetailScreen({super.key, required this.skillId});

  final String skillId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(skillContentProvider);
    return content.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Bài học')),
        body: const LoadingView(),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Bài học')),
        body: ErrorView(
          message: 'Không tải được bài học.',
          onRetry: () => ref.invalidate(skillContentProvider),
        ),
      ),
      data: (c) {
        final skill = c.skillById(skillId);
        if (skill == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Bài học')),
            body: const EmptyView(message: 'Không tìm thấy bài học này.'),
          );
        }
        return _SkillBody(
          skill: skill,
          levelTitle: c.levelById(skill.levelId)?.title,
        );
      },
    );
  }
}

class _SkillBody extends ConsumerWidget {
  const _SkillBody({required this.skill, required this.levelTitle});

  final Skill skill;
  final String? levelTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final progress = ref.watch(skillProgressProvider);
    final done = progress.value?[skill.id];
    return Scaffold(
      appBar: AppBar(title: Text(skill.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            '${levelTitle ?? ''} · ${skill.estimatedMinutes} phút',
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          Text(skill.summary, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          if (done != null) _DoneBanner(progress: done),
          for (final s in skill.sections) _SectionView(section: s),
          _KeyPoints(points: skill.keyPoints),
          const SizedBox(height: 16),
          if (skill.practiceRecipeIds.isNotEmpty)
            _Practice(ids: skill.practiceRecipeIds),
          const SizedBox(height: 16),
          if (skill.relatedTipIds.isNotEmpty)
            _RelatedTips(ids: skill.relatedTipIds),
          if (done == null && skill.isTheoryOnly)
            FilledButton.icon(
              onPressed: () => markSkillDone(ref, skill.id),
              icon: const Icon(Icons.check),
              label: const Text('Tôi đã nắm được'),
            ),
          if (done != null)
            TextButton.icon(
              onPressed: () => unmarkSkill(ref, skill.id),
              icon: const Icon(Icons.undo),
              label: const Text('Đánh dấu chưa xong'),
            ),
        ],
      ),
    );
  }
}

class _DoneBanner extends StatelessWidget {
  const _DoneBanner({required this.progress});

  final SkillProgress progress;

  @override
  Widget build(BuildContext context) {
    final when = formatDateTimeVi(
      DateTime.fromMillisecondsSinceEpoch(progress.completedAtMs),
    );
    final how = progress.method == SkillMethod.cooked
        ? 'nấu món thực hành'
        : 'tự đánh dấu';
    return Card(
      color: Colors.green.shade50,
      child: ListTile(
        leading: const Icon(Icons.check_circle, color: Colors.green),
        title: const Text('Đã hoàn thành kỹ năng này'),
        subtitle: Text('$when · $how'),
      ),
    );
  }
}

class _SectionView extends StatelessWidget {
  const _SectionView({required this.section});

  final SkillSection section;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = section.body;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(section.heading, style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          if (body != null) Text(body, style: theme.textTheme.bodyLarge),
          for (var i = 0; i < section.bullets.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 22,
                    child: Text('•', style: theme.textTheme.bodyLarge),
                  ),
                  Expanded(
                    child: Text(
                      section.bullets[i],
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _KeyPoints extends StatelessWidget {
  const _KeyPoints({required this.points});

  final List<String> points;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 16),
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ghi nhớ nhanh', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            for (final p in points)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(p)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Practice extends ConsumerWidget {
  const _Practice({required this.ids});

  final List<String> ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Thực hành', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Nấu xong một trong các món dưới đây (bấm Hoàn thành trong chế độ nấu) '
          'là kỹ năng này tự hoàn thành.',
          style: theme.textTheme.bodyMedium,
        ),
        for (final id in ids) _PracticeTile(recipeId: id),
      ],
    );
  }
}

/// Mục "Mẹo liên quan": liên kết sang chi tiết mẹo (`/tips/:id`). Ẩn khi chưa nạp được mẹo.
class _RelatedTips extends ConsumerWidget {
  const _RelatedTips({required this.ids});

  final List<String> ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(tipContentProvider).value;
    if (content == null) return const SizedBox.shrink();
    final tips = [for (final id in ids) ?content.tipById(id)];
    if (tips.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Mẹo liên quan', style: Theme.of(context).textTheme.titleLarge),
        for (final t in tips)
          Card(
            child: ListTile(
              leading: const Icon(Icons.lightbulb_outline),
              title: Text(t.question),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/tips/${t.id}'),
            ),
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _PracticeTile extends ConsumerWidget {
  const _PracticeTile({required this.recipeId});

  final String recipeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recipe = ref.watch(recipeByIdProvider(recipeId)).value;
    // Món không còn trong thư viện thì không hiện nút (tránh mở trang trống).
    if (recipe == null) return const SizedBox.shrink();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.restaurant_menu),
        title: Text(recipe.title),
        subtitle: Text('${recipe.totalMinutes} phút'),
        trailing: FilledButton(
          onPressed: () => context.push('/recipes/${recipe.id}'),
          child: const Text('Nấu món này'),
        ),
        onTap: () => context.push('/recipes/${recipe.id}'),
      ),
    );
  }
}
