import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../data/content/study_models.dart';
import '../../exercises/exercise_screen.dart';
import '../learn_widgets.dart';

/// Nội dung "Hiểu nhanh": pattern, cấu trúc, nghĩa, giải thích và nút Thêm vào ôn tập.
/// Dùng chung cho tab 1 (M8) và bước "Giải mã" của luồng 4 bước (M10).
List<Widget> grammarQuickChildren(BuildContext context, GrammarItem item) {
  final r = item.row;
  final t = Theme.of(context).textTheme;
  return [
    Text(r.pattern, key: const ValueKey('grammar_pattern'), style: t.headlineMedium),
    const SizedBox(height: 8),
    InfoRow('Cấu trúc', r.structure),
    InfoRow('Nghĩa', r.meaningVi),
    if (r.usageNotes != null && r.usageNotes!.isNotEmpty) ...[
      const SizedBox(height: 8),
      Text('Giải thích', style: t.titleMedium),
      const SizedBox(height: 4),
      Text(r.usageNotes!, key: const ValueKey('grammar_usage'), style: t.bodyLarge),
    ],
    const SizedBox(height: 16),
    Align(
      alignment: Alignment.centerLeft,
      child: AddToReviewButton(uid: r.uid, itemType: 'grammar'),
    ),
  ];
}

/// Tab 1 "Hiểu nhanh": pattern, cấu trúc, nghĩa, giải thích và nút Thêm vào ôn tập.
class GrammarQuickTab extends StatelessWidget {
  const GrammarQuickTab({super.key, required this.item});

  final GrammarItem item;

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(16), children: grammarQuickChildren(context, item));
}

/// Khung chữ "So sánh mẫu dễ nhầm" (`compare_notes` dạng văn bản).
class GrammarCompareBox extends StatelessWidget {
  const GrammarCompareBox({super.key, required this.notes});

  final String notes;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('grammar_compare'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.compare_arrows, color: scheme.onTertiaryContainer),
              const SizedBox(width: 8),
              Text(
                'So sánh mẫu dễ nhầm',
                style: t.titleSmall?.copyWith(color: scheme.onTertiaryContainer, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(notes, style: TextStyle(color: scheme.onTertiaryContainer)),
        ],
      ),
    );
  }
}

/// Tab 2 "Ví dụ & So sánh": ví dụ ruby + audio có tô cụm ngữ pháp, khung so sánh mẫu dễ nhầm.
class GrammarExamplesTab extends StatelessWidget {
  const GrammarExamplesTab({super.key, required this.item});

  final GrammarItem item;

  @override
  Widget build(BuildContext context) {
    final r = item.row;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final hasCompare = r.compareNotes != null && r.compareNotes!.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Ví dụ', style: t.titleMedium),
        if (item.examples.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Chưa có ví dụ cho mẫu này.', style: TextStyle(color: scheme.onSurfaceVariant)),
          )
        else
          for (final e in item.examples) ExampleTile(example: e, mediaDir: item.mediaDir, grammarPattern: r.pattern),
        if (hasCompare) ...[const SizedBox(height: 16), GrammarCompareBox(notes: r.compareNotes!)],
      ],
    );
  }
}

/// Tab 3 "Luyện ngay": chạy câu hỏi của mẫu ngay trong tab bằng [ExerciseRunner] (chấm, combo/feedback M6,
/// ghi Sổ lỗi sai `drill` dùng chung với màn bài tập). Giữ trạng thái khi chuyển tab.
class GrammarPracticeTab extends ConsumerStatefulWidget {
  const GrammarPracticeTab({super.key, required this.grammarUid});

  final String grammarUid;

  @override
  ConsumerState<GrammarPracticeTab> createState() => _GrammarPracticeTabState();
}

class _GrammarPracticeTabState extends ConsumerState<GrammarPracticeTab> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final qs = ref.watch(exercisesProvider('grammar:${widget.grammarUid}'));
    return qs.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Không tải được bài tập: $e')),
      data: (list) {
        if (list.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Chưa có bài tập cho mẫu này', key: ValueKey('grammar_no_exercises')),
                  const SizedBox(height: 12),
                  AddToReviewButton(uid: widget.grammarUid, itemType: 'grammar'),
                ],
              ),
            ),
          );
        }
        return Column(
          children: [
            Expanded(
              child: ExerciseRunner(
                key: const ValueKey('grammar_runner'),
                questions: list,
                onResult: (q, correct) => recordDrillResult(ref, q, correct),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: OutlinedButton.icon(
                key: const ValueKey('grammar_exercises'),
                onPressed: () => context.push(Routes.exercises('grammar', widget.grammarUid)),
                icon: const Icon(Icons.edit_note),
                label: const Text('Làm bài tập toàn màn hình'),
              ),
            ),
          ],
        );
      },
    );
  }
}
