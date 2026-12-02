import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/router.dart';
import '../../app/study_providers.dart';
import '../../data/mistakes/mistake_repository.dart';
import '../../core/widgets/ruby_text.dart';
import '../../data/grammar/grammar_drill_ref.dart';
import '../../data/chat/chat_context_ref.dart';
import '../chat/chat_launcher.dart';
import '../exercises/practice_runner.dart';

String sourceLabel(String source) => switch (source) {
  MistakeSource.exam => 'Phòng thi',
  MistakeSource.quiz => 'Quick Quiz',
  MistakeSource.drill => 'Bài tập ngữ pháp',
  _ => source,
};

/// Nhãn nguồn của một dòng: câu chia thể (`conj:*`, M9.4) hiện "Chia thể"; mini-drill (`drill:*`, M10) hiện
/// "Luyện nhanh ngữ pháp"; còn lại theo nguồn.
String rowSourceLabel(String questionUid, String source) => questionUid.startsWith('conj:')
    ? 'Chia thể'
    : questionUid.startsWith('drill:')
    ? 'Luyện nhanh ngữ pháp'
    : sourceLabel(source);

/// Đề hiển thị của mini-drill trong danh sách lỗi sai.
String _drillPrompt(GrammarDrillRef ref) => switch (ref.drill) {
  BuildDrill(:final vi) => 'Xếp câu: $vi',
  ClozeDrill(:final promptJp) => promptJp,
  SpotErrorDrill(:final sentenceChunks) => 'Tìm lỗi: ${sentenceChunks.join()}',
};

String _promptOf(Question q) => switch (q) {
  McqQuestion() => q.promptJp,
  StarOrderQuestion() => '${q.promptPrefix}＿＿＿★＿＿${q.promptSuffix}',
  _ => q.explanationVi,
};

/// Danh sách câu sai chưa giải quyết: làm lại, đưa vào ôn tập, xoá.
class MistakeBankScreen extends ConsumerWidget {
  const MistakeBankScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(mistakeEntriesProvider);
    final repo = ref.read(mistakeRepositoryProvider);

    Future<void> retry(List<MistakeEntry> list) async {
      await context.push(Routes.mistakeRetry, extra: list);
      ref.invalidate(mistakeEntriesProvider);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Sổ lỗi sai')),
      body: entries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Không tải được Sổ lỗi sai: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const Center(
              child: Text('Chưa có câu sai nào cần ôn lại. Giỏi lắm!', key: ValueKey('mistake_empty')),
            );
          }
          final playable = [
            for (final e in list)
              if (e.playable) e,
          ];
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (playable.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    key: const ValueKey('mistake_retry_all'),
                    onPressed: () => retry(playable),
                    icon: const Icon(Icons.replay),
                    label: Text('Làm lại tất cả (${playable.length})'),
                  ),
                ),
              for (final e in list)
                Card(
                  key: ValueKey('mistake_${e.row.questionUid}'),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!e.playable)
                          const Text('Nội dung không còn', key: ValueKey('mistake_gone'))
                        else if (e.drill != null)
                          RubyText(_drillPrompt(e.drill!), style: Theme.of(context).textTheme.titleMedium)
                        else
                          RubyText(_promptOf(e.question!), style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          '${rowSourceLabel(e.row.questionUid, e.row.source)} · sai ${e.row.wrongCount} lần',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        OverflowBar(
                          alignment: MainAxisAlignment.end,
                          children: [
                            if (e.playable) ...[
                              TextButton(
                                key: ValueKey('retry_${e.row.questionUid}'),
                                onPressed: () => retry([e]),
                                child: const Text('Làm lại'),
                              ),
                              AskSenseiButton(
                                key: ValueKey('ask_sensei_${e.row.questionUid}'),
                                target: ChatContextRef.question(e.row.questionUid),
                                what: 'câu sai',
                              ),
                              TextButton(
                                key: ValueKey('to_srs_${e.row.questionUid}'),
                                onPressed: () async {
                                  final n = await repo.addToReview(e.row);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          n > 0 ? 'Đã thêm $n thẻ vào ôn tập.' : 'Các mục này đã có trong ôn tập.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                child: const Text('Đưa vào ôn tập'),
                              ),
                            ],
                            TextButton(
                              key: ValueKey('delete_${e.row.questionUid}'),
                              onPressed: () async {
                                await repo.delete(e.row.questionUid);
                                ref.invalidate(mistakeEntriesProvider);
                              },
                              child: const Text('Xoá'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Làm lại các câu sai: đúng -> đã giải quyết; sai -> wrong_count tăng.
class MistakeRetryScreen extends ConsumerWidget {
  const MistakeRetryScreen({super.key, required this.entries});

  final List<MistakeEntry> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(mistakeRepositoryProvider);
    final byUid = {for (final e in entries) e.row.questionUid: e.row};
    return Scaffold(
      appBar: AppBar(title: const Text('Làm lại câu sai')),
      body: entries.isEmpty
          ? const Center(child: Text('Không có câu nào để làm lại.'))
          : PracticeRunner(
              items: [for (final e in entries) e.drill != null ? DrillItem(e.drill!) : QuestionItem(e.question!)],
              onResult: (item, correct) {
                final row = byUid[item.uid];
                if (row == null) return;
                unawaited(
                  correct
                      ? repo.markResolved(item.uid)
                      : repo.recordWrong(
                          questionUid: item.uid,
                          source: row.source,
                          itemUids: MistakeRepository.itemUidsOf(row),
                        ),
                );
              },
            ),
    );
  }
}
