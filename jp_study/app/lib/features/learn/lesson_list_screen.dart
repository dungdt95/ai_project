import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';

/// Danh sách bài học của các gói đang bật; lọc theo gói và cấp JLPT.
class LessonListScreen extends ConsumerWidget {
  const LessonListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(lessonFilterProvider);
    final ctl = ref.read(lessonFilterProvider.notifier);
    final packs = [
      for (final p in ref.watch(installedPacksProvider).asData?.value ?? const [])
        if (p.isEnabled) p,
    ];
    final levels = {
      for (final p in packs)
        if (p.jlptLevel != null) p.jlptLevel!,
    }.toList()..sort();
    final lessons = ref.watch(lessonListProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Học')),
      body: Column(
        children: [
          if (packs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (levels.length > 1)
                    DropdownButton<String?>(
                      key: const ValueKey('filter_level'),
                      value: levels.contains(filter.jlptLevel) ? filter.jlptLevel : null,
                      hint: const Text('Cấp độ'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Mọi cấp độ')),
                        for (final l in levels) DropdownMenuItem(value: l, child: Text(l)),
                      ],
                      onChanged: ctl.setLevel,
                    ),
                  if (packs.length > 1)
                    DropdownButton<String?>(
                      key: const ValueKey('filter_pack'),
                      value: packs.any((p) => p.packId == filter.packId) ? filter.packId : null,
                      hint: const Text('Gói'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Mọi gói')),
                        for (final p in packs) DropdownMenuItem(value: p.packId, child: Text(p.name)),
                      ],
                      onChanged: ctl.setPack,
                    ),
                ],
              ),
            ),
          Expanded(
            child: lessons.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Không tải được danh sách bài: $e')),
              data: (list) => list.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'Chưa có bài học nào. Hãy nạp và bật một gói nội dung trong "Quản lý gói nội dung".',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView(
                      children: [
                        for (final s in list)
                          Card(
                            child: ListTile(
                              key: ValueKey('lesson_${s.lesson.uid}'),
                              title: Text(s.lesson.title),
                              subtitle: Text(
                                '${s.pack.name}${s.pack.jlptLevel != null ? ' · ${s.pack.jlptLevel}' : ''}\n'
                                '${s.vocabCount} từ · ${s.kanjiCount} Kanji · ${s.grammarCount} ngữ pháp',
                              ),
                              isThreeLine: true,
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => context.push(Routes.lesson(s.lesson.uid)),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
