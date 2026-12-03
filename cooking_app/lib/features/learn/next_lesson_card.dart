import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/skill_providers.dart';

/// Thẻ "Bài học tiếp theo" ở Home; ẩn khi chưa tải được hoặc đã xong cả lộ trình.
class NextLessonCard extends ConsumerWidget {
  const NextLessonCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skill = ref.watch(nextSkillProvider).value;
    if (skill == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          leading: const Icon(Icons.school, size: 36),
          title: const Text('Bài học tiếp theo'),
          subtitle: Text('${skill.title} · ${skill.estimatedMinutes} phút'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/learn/${skill.id}'),
        ),
      ),
    );
  }
}
