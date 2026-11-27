import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/m6_providers.dart';
import '../../data/gamification/combo_tracker.dart';
import '../exercises/exercise_widgets.dart';
import '../widgets/combo_badge.dart';

/// Làm lần lượt các câu của Boss: dùng lại widget `mcq`/`star_order` của bài tập, combo + âm/rung như M6.
/// Gọi [onAnswered] ngay khi chấm từng câu (để ghi Sổ lỗi sai) và [onFinished] (đúng, tổng) khi hết câu.
class BossPlayView extends ConsumerStatefulWidget {
  const BossPlayView({super.key, required this.questions, required this.onAnswered, required this.onFinished});

  final List<Question> questions;
  final void Function(Question question, bool correct) onAnswered;
  final void Function(int correct, int total) onFinished;

  @override
  ConsumerState<BossPlayView> createState() => _BossPlayViewState();
}

class _BossPlayViewState extends ConsumerState<BossPlayView> {
  final _combo = ComboTracker();
  int _index = 0, _correct = 0;
  bool _answered = false, _lastCorrect = false;

  void _onAnswered(bool correct) {
    widget.onAnswered(widget.questions[_index], correct);
    final fb = ref.read(feedbackServiceProvider);
    if (_combo.record(positive: correct) case final n?) {
      fb.comboMilestone(n);
    } else if (correct) {
      fb.correct();
    } else {
      fb.wrong();
    }
    setState(() {
      _answered = true;
      _lastCorrect = correct;
    });
  }

  void _next() {
    if (_lastCorrect) _correct++;
    if (_index + 1 >= widget.questions.length) {
      widget.onFinished(_correct, widget.questions.length);
      return;
    }
    setState(() {
      _index++;
      _answered = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.questions[_index];
    final last = _index == widget.questions.length - 1;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Text('Câu ${_index + 1}/${widget.questions.length}', style: Theme.of(context).textTheme.labelLarge),
            const Spacer(),
            ComboBadge(combo: _combo.current),
          ],
        ),
        const SizedBox(height: 12),
        // Key theo uid để mỗi câu có State (controller) riêng.
        switch (q) {
          McqQuestion() => McqExercise(key: ValueKey(q.uid), question: q, onAnswered: _onAnswered),
          StarOrderQuestion() => StarOrderExercise(key: ValueKey(q.uid), question: q, onAnswered: _onAnswered),
          _ => const Text('Kiểu câu hỏi này chưa được hỗ trợ.'),
        },
        if (_answered) ...[
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('boss_next'),
            onPressed: _next,
            child: Text(last ? 'Xem kết quả' : 'Câu tiếp'),
          ),
        ],
      ],
    );
  }
}
