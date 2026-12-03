import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/skill_providers.dart';
import '../../data/tip_providers.dart';
import '../../models/skill.dart';
import '../../models/tip.dart';
import '../shared_states.dart';
import 'ask_chef_sheet.dart';

/// Chi tiết một mẹo hoặc một mục thay thế (`/tips/:id`).
class TipDetailScreen extends ConsumerWidget {
  const TipDetailScreen({super.key, required this.tipId});

  final String tipId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(tipContentProvider);
    return content.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Mẹo bếp')),
        body: const LoadingView(),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Mẹo bếp')),
        body: ErrorView(
          message: 'Không tải được mẹo bếp.',
          onRetry: () => ref.invalidate(tipContentProvider),
        ),
      ),
      data: (c) {
        final entry = c.entryById(tipId);
        if (entry == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Mẹo bếp')),
            body: const EmptyView(message: 'Không tìm thấy mẹo này.'),
          );
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Mẹo bếp')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              switch (entry) {
                Tip() => _TipBody(tip: entry),
                Substitute() => _SubstituteBody(sub: entry),
              },
              if (entry is Tip) _RelatedSkills(tipId: entry.id),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => showAskChefSheet(context),
                icon: const Icon(Icons.smart_toy_outlined),
                label: const Text('Hỏi thêm AI Chef'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TipBody extends StatelessWidget {
  const _TipBody({required this.tip});

  final Tip tip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Chip(label: Text(tip.category.label)),
        const SizedBox(height: 8),
        Text(
          tip.question,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          tip.answer,
          style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
        ),
      ],
    );
  }
}

class _SubstituteBody extends StatelessWidget {
  const _SubstituteBody({required this.sub});

  final Substitute sub;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Chip(label: Text('Thay thế nguyên liệu')),
        const SizedBox(height: 8),
        Text(
          'Thiếu ${sub.ingredient}? Dùng thay:',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        for (final o in sub.options)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text('Tỉ lệ: ${o.ratio}', style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 4),
                  Text(o.note, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// "Kỹ năng liên quan": các bài học trỏ tới mẹo này qua `relatedTipIds`.
class _RelatedSkills extends ConsumerWidget {
  const _RelatedSkills({required this.tipId});

  final String tipId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skills = ref.watch(skillContentProvider).value?.skillsForTip(tipId);
    if (skills == null || skills.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          'Kỹ năng liên quan',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        for (final Skill s in skills)
          Card(
            child: ListTile(
              leading: const Icon(Icons.school_outlined),
              title: Text(s.title),
              subtitle: Text(s.summary, maxLines: 2),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/learn/${s.id}'),
            ),
          ),
      ],
    );
  }
}
