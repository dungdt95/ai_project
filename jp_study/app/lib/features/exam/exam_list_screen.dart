import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/exam_providers.dart';
import '../../app/router.dart';

/// Danh sách đề thi của các gói đang bật, lọc theo cấp N5–N1; mỗi đề hiện số lần thi và điểm cao nhất.
class ExamListScreen extends ConsumerWidget {
  const ExamListScreen({super.key});

  static const levels = ['N5', 'N4', 'N3', 'N2', 'N1'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level = ref.watch(examLevelProvider);
    final entries = ref.watch(examEntriesProvider);
    final stats = ref.watch(examStatsProvider).asData?.value ?? const {};
    final open = ref.watch(examInProgressProvider).asData?.value ?? const {};
    return Scaffold(
      appBar: AppBar(title: const Text('Thi thử JLPT')),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final l in [null, ...levels])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: ValueKey('level_${l ?? 'all'}'),
                      label: Text(l ?? 'Tất cả'),
                      selected: level == l,
                      onSelected: (_) => ref.read(examLevelProvider.notifier).set(l),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: entries.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Không tải được danh sách đề: $e')),
              data: (list) => list.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Chưa có đề thi nào. Hãy nạp và bật một gói có đề thi trong "Quản lý gói nội dung".',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView(
                      children: [
                        for (final e in list)
                          Card(
                            child: ListTile(
                              key: ValueKey('exam_${e.uid}'),
                              title: Text(e.exam.title),
                              isThreeLine: true,
                              subtitle: Text(
                                '${e.exam.jlptLevel ?? '—'} · ${e.questionCount} câu · ${e.totalMinutes} phút · ${e.packName}\n'
                                '${_statsText(stats[e.uid]?.attempts ?? 0, stats[e.uid]?.bestScore, e.exam.scoreGroups.fold(0, (a, g) => a + g.max))}'
                                '${open.containsKey(e.uid) ? ' · Đang làm dở' : ''}',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => context.push(Routes.examDetail(e.uid)),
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

  static String _statsText(int attempts, int? best, int max) =>
      attempts == 0 ? 'Chưa thi lần nào' : 'Đã thi $attempts lần · Cao nhất ${best ?? 0}/$max';
}
