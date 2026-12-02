import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/providers.dart';
import '../../app/study_providers.dart';
import '../../data/mistakes/mistake_repository.dart';
import 'practice_runner.dart';

/// Làm lần lượt các bài tập của một mẫu ngữ pháp / một bài. [scope] = `grammar:<uid>` hoặc `lesson:<uid>`.
class ExerciseScreen extends ConsumerWidget {
  const ExerciseScreen({super.key, required this.scope, this.title = 'Bài tập'});

  final String scope;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final qs = ref.watch(exercisesProvider(scope));
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: qs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Không tải được bài tập: $e')),
        data: (list) => list.isEmpty
            ? const Center(
                child: Padding(padding: EdgeInsets.all(24), child: Text('Chưa có bài tập cho mục này.')),
              )
            : ExerciseRunner(
                questions: list,
                // Câu sai tự vào Sổ lỗi sai (M3.4).
                onResult: (q, correct) => recordDrillResult(ref, q, correct),
              ),
      ),
    );
  }
}

/// Ghi kết quả một câu bài tập vào Sổ lỗi sai (`source = drill`); dùng chung cho màn bài tập và tab Luyện ngay.
void recordDrillResult(WidgetRef ref, Question q, bool correct) => unawaited(
  ref
      .read(mistakeRepositoryProvider)
      .recordAnswer(questionUid: q.uid, source: MistakeSource.drill, correct: correct, itemUids: q.linkedUids),
);

/// Như [recordDrillResult] nhưng cho mục luyện tập bất kỳ (câu hỏi gói hoặc mini-drill `drill:<grammar_uid>:<i>`).
void recordPracticeResult(WidgetRef ref, PracticeItem item, bool correct) => unawaited(
  ref
      .read(mistakeRepositoryProvider)
      .recordAnswer(questionUid: item.uid, source: MistakeSource.drill, correct: correct, itemUids: item.linkedUids),
);

/// Chạy một danh sách câu hỏi: hiện từng câu, "Câu tiếp" sau khi trả lời, tổng kết cuối.
/// Lớp bọc mỏng quanh [PracticeRunner] (nơi có toàn bộ logic, dùng chung với mini-drill).
class ExerciseRunner extends StatelessWidget {
  const ExerciseRunner({super.key, required this.questions, this.onResult});

  final List<Question> questions;

  /// Gọi ngay khi một câu được chấm (trước "Câu tiếp") — dùng để ghi lỗi sai/giải quyết lỗi.
  final void Function(Question question, bool correct)? onResult;

  @override
  Widget build(BuildContext context) => PracticeRunner(
    items: [for (final q in questions) QuestionItem(q)],
    onResult: onResult == null
        ? null
        : (item, correct) {
            if (item is QuestionItem) onResult!(item.question, correct);
          },
  );
}
