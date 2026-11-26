import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/study_providers.dart';
import '../../data/srs/review_service.dart';
import '../../core/widgets/ruby_text.dart';

/// Màn hình chính tạm: lối vào Học (M2), Ôn tập/Quiz/Sổ lỗi sai (M3), Pack Manager và Cài đặt. Thi thử JLPT (M4).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packs = ref.watch(installedPacksProvider).asData?.value ?? const [];
    final enabled = packs.where((p) => p.isEnabled).length;
    final textTheme = Theme.of(context).textTheme;
    final queue = ref.watch(reviewQueueProvider(ReviewTypeFilter.all)).asData?.value;
    final mistakes = ref.watch(unresolvedMistakeCountProvider).asData?.value ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('JP Study')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('日本語を勉強しましょう', style: textTheme.titleMedium),
                  const SizedBox(height: 8),
                  RubyText('{毎朝|まいあさ}パンを{食|た}べます。', style: textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(
                    packs.isEmpty
                        ? 'Chưa có gói nội dung nào. Hãy nạp gói .jpack để bắt đầu.'
                        : 'Đã cài ${packs.length} gói ($enabled đang bật).',
                  ),
                ],
              ),
            ),
          ),
          ListTile(
            key: const ValueKey('home_learn'),
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('Học'),
            subtitle: const Text('Bài học, từ vựng, Kanji, ngữ pháp, flashcard, bài tập'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.learn),
          ),
          ListTile(
            key: const ValueKey('home_review'),
            leading: const Icon(Icons.replay_circle_filled_outlined),
            title: const Text('Ôn tập'),
            subtitle: Text(
              '${queue?.due.length ?? 0} thẻ đến hạn · ${queue?.fresh.length ?? 0} thẻ mới hôm nay',
              key: const ValueKey('home_review_counts'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.review),
          ),
          ListTile(
            key: const ValueKey('home_quiz'),
            leading: const Icon(Icons.quiz_outlined),
            title: const Text('Quick Quiz'),
            subtitle: const Text('Tự sinh câu hỏi từ từ vựng và Kanji'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.quiz),
          ),
          ListTile(
            key: const ValueKey('home_mistakes'),
            leading: const Icon(Icons.error_outline),
            title: const Text('Sổ lỗi sai'),
            subtitle: Text('$mistakes câu chưa giải quyết', key: const ValueKey('home_mistake_count')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.mistakes),
          ),
          ListTile(
            key: const ValueKey('home_exam'),
            leading: const Icon(Icons.assignment_outlined),
            title: const Text('Thi thử JLPT'),
            subtitle: const Text('Đề thi offline: Thi thật có giờ hoặc Luyện tập'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.exam),
          ),
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: const Text('Quản lý gói nội dung'),
            subtitle: const Text('Nạp từ file hoặc Google Drive, bật/tắt, xoá'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.packs),
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Cài đặt'),
            subtitle: const Text('Giao diện, furigana, thẻ mới mỗi ngày, mức nhớ'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.settings),
          ),
        ],
      ),
    );
  }
}
