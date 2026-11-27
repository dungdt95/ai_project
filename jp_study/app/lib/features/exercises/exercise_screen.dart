import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/m6_providers.dart';
import '../../app/providers.dart';
import '../../app/study_providers.dart';
import '../../data/gamification/combo_tracker.dart';
import '../../data/mistakes/mistake_repository.dart';
import '../widgets/combo_badge.dart';
import 'exercise_controllers.dart';
import 'exercise_widgets.dart';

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

/// Chạy một danh sách câu hỏi: hiện từng câu, "Câu tiếp" sau khi trả lời, tổng kết cuối.
class ExerciseRunner extends ConsumerStatefulWidget {
  const ExerciseRunner({super.key, required this.questions, this.onResult});

  final List<Question> questions;

  /// Gọi ngay khi một câu được chấm (trước "Câu tiếp") — dùng để ghi lỗi sai/giải quyết lỗi.
  final void Function(Question question, bool correct)? onResult;

  @override
  ConsumerState<ExerciseRunner> createState() => _ExerciseRunnerState();
}

class _ExerciseRunnerState extends ConsumerState<ExerciseRunner> {
  bool _pendingCorrect = false;
  var _combo = ComboTracker();
  late ExerciseSession _session = ExerciseSession(widget.questions);
  bool _answered = false;

  void _onAnswered(bool correct) {
    // Câu hiện tại đã chấm; ghi kết quả khi bấm "Câu tiếp" để index không nhảy sớm.
    _pendingCorrect = correct;
    final q = _session.current;
    if (q != null) widget.onResult?.call(q, correct);
    // Combo + âm/rung (M6.3): chỉ hiển thị, không ảnh hưởng gì khác.
    final fb = ref.read(feedbackServiceProvider);
    if (_combo.record(positive: correct) case final n?) {
      fb.comboMilestone(n);
    } else if (correct) {
      fb.correct();
    } else {
      fb.wrong();
    }
    setState(() => _answered = true);
  }

  void _next() {
    setState(() {
      _session.record(_pendingCorrect);
      _answered = false;
    });
    if (_session.current == null) ref.read(feedbackServiceProvider).sessionDone();
  }

  void _restart() => setState(() {
    _session = ExerciseSession(widget.questions);
    _answered = false;
    _combo = ComboTracker();
  });

  @override
  Widget build(BuildContext context) {
    final q = _session.current;
    if (q == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.emoji_events_outlined, size: 56),
              const SizedBox(height: 12),
              Text(
                'Hoàn thành: ${_session.correctCount}/${_session.total} câu đúng',
                key: const ValueKey('summary'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _restart, child: const Text('Làm lại')),
            ],
          ),
        ),
      );
    }
    final last = _session.index == _session.total - 1;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Text('Câu ${_session.index + 1}/${_session.total}', style: Theme.of(context).textTheme.labelLarge),
            const Spacer(),
            ComboBadge(combo: _combo.current),
          ],
        ),
        const SizedBox(height: 12),
        // Key theo uid để mỗi câu có State (controller) riêng.
        switch (q) {
          McqQuestion() => McqExercise(key: ValueKey(q.uid), question: q, onAnswered: _onAnswered),
          StarOrderQuestion() => StarOrderExercise(key: ValueKey(q.uid), question: q, onAnswered: _onAnswered),
          _ => const Text('Kiểu câu hỏi này chưa được hỗ trợ trong bài tập.'),
        },
        if (_answered) ...[
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('next_button'),
            onPressed: _next,
            child: Text(last ? 'Xem kết quả' : 'Câu tiếp'),
          ),
        ],
      ],
    );
  }
}
