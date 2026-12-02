import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../../../app/providers.dart';
import '../../../../app/router.dart';
import '../../../../data/grammar/grammar_drill_ref.dart';
import '../../../exercises/exercise_screen.dart';
import '../../../exercises/practice_runner.dart';
import '../../learn_widgets.dart';

/// Bước 4 "Luyện nhanh": chạy lần lượt các mini-drill của mẫu, rồi tới câu hỏi `linked_uids`.
/// Sai → Sổ lỗi sai (`drill:<grammar_uid>:<i>` cho drill, uid câu hỏi cho câu của gói). Giữ trạng thái khi đổi bước.
class PracticeStep extends ConsumerStatefulWidget {
  const PracticeStep({super.key, required this.grammarUid, required this.extras});

  final String grammarUid;
  final GrammarExtras? extras;

  @override
  ConsumerState<PracticeStep> createState() => _PracticeStepState();
}

class _PracticeStepState extends ConsumerState<PracticeStep> with AutomaticKeepAliveClientMixin {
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
        final items = <PracticeItem>[
          for (final d in GrammarDrillRef.allOf(widget.grammarUid, widget.extras)) DrillItem(d),
          for (final q in list) QuestionItem(q),
        ];
        if (items.isEmpty) {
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
              child: PracticeRunner(
                key: const ValueKey('grammar_runner'),
                items: items,
                onResult: (item, correct) => recordPracticeResult(ref, item, correct),
              ),
            ),
            if (list.isNotEmpty)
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
