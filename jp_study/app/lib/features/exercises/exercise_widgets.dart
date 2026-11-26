import 'package:flutter/material.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../core/widgets/ruby_text.dart';
import 'exercise_controllers.dart';

/// Khung kết quả đúng/sai + giải thích, dùng chung cho các kiểu bài tập.
class ExerciseFeedback extends StatelessWidget {
  const ExerciseFeedback({super.key, required this.correct, required this.explanation, this.fullSentence});

  final bool correct;
  final String explanation;
  final String? fullSentence;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = correct ? scheme.primaryContainer : scheme.errorContainer;
    final onColor = correct ? scheme.onPrimaryContainer : scheme.onErrorContainer;
    return Container(
      key: ValueKey(correct ? 'result_correct' : 'result_wrong'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(correct ? Icons.check_circle : Icons.cancel, color: onColor),
              const SizedBox(width: 8),
              Text(
                correct ? 'Chính xác!' : 'Chưa đúng',
                style: TextStyle(color: onColor, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          if (fullSentence != null) ...[
            const SizedBox(height: 8),
            Text('Câu đúng:', style: TextStyle(color: onColor)),
            Text(
              fullSentence!,
              key: const ValueKey('full_sentence'),
              style: TextStyle(color: onColor, fontSize: 18),
            ),
          ],
          const SizedBox(height: 8),
          Text(explanation, style: TextStyle(color: onColor)),
        ],
      ),
    );
  }
}

/// Câu `mcq`: chạm một phương án để chấm ngay.
class McqExercise extends StatefulWidget {
  const McqExercise({super.key, required this.question, required this.onAnswered});

  final McqQuestion question;
  final ValueChanged<bool> onAnswered;

  @override
  State<McqExercise> createState() => _McqExerciseState();
}

class _McqExerciseState extends State<McqExercise> {
  late final McqController _c = McqController(widget.question);

  void _pick(int i) {
    if (_c.select(i)) {
      setState(() {});
      widget.onAnswered(_c.isCorrect);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RubyText(q.promptJp, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        for (var i = 0; i < q.options.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: OutlinedButton(
              key: ValueKey('option_$i'),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.all(14),
                backgroundColor: !_c.answered
                    ? null
                    : i == q.correctAnswer
                    ? scheme.primaryContainer
                    : i == _c.selected
                    ? scheme.errorContainer
                    : null,
              ),
              onPressed: _c.answered ? null : () => _pick(i),
              child: Text(q.options[i], style: const TextStyle(fontSize: 18)),
            ),
          ),
        if (_c.answered) ...[
          const SizedBox(height: 12),
          ExerciseFeedback(correct: _c.isCorrect, explanation: q.explanationVi),
        ],
      ],
    );
  }
}

/// Câu `star_order`: 4 ô trống, chạm mảnh để đặt, chạm ô để gỡ, bấm "Kiểm tra".
class StarOrderExercise extends StatefulWidget {
  const StarOrderExercise({super.key, required this.question, required this.onAnswered});

  final StarOrderQuestion question;
  final ValueChanged<bool> onAnswered;

  @override
  State<StarOrderExercise> createState() => _StarOrderExerciseState();
}

class _StarOrderExerciseState extends State<StarOrderExercise> {
  late final StarOrderController _c = StarOrderController(widget.question);

  void _check() {
    final r = _c.check();
    if (r == null) return;
    setState(() {});
    widget.onAnswered(r.isCorrect);
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    final scheme = Theme.of(context).colorScheme;
    final slots = _c.slots;
    const textStyle = TextStyle(fontSize: 20);

    Widget slot(int i) {
      final piece = slots[i];
      final isStar = i == q.starPosition;
      return InkWell(
        key: ValueKey('slot_$i'),
        onTap: piece == null ? null : () => setState(() => _c.remove(i)),
        child: Container(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: piece == null ? null : scheme.secondaryContainer,
            border: Border.all(color: isStar ? scheme.primary : scheme.outline, width: isStar ? 2 : 1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isStar)
                Text(
                  '★',
                  key: ValueKey('star_$i'),
                  style: TextStyle(color: scheme.primary, fontSize: 18),
                ),
              if (piece != null) Text(q.pieces[piece], style: textStyle),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (q.promptPrefix.isNotEmpty) Text(q.promptPrefix, style: textStyle),
            for (var i = 0; i < slots.length; i++) slot(i),
            if (q.promptSuffix.isNotEmpty) Text(q.promptSuffix, style: textStyle),
          ],
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < q.pieces.length; i++)
              FilledButton.tonal(
                key: ValueKey('piece_$i'),
                onPressed: _c.isPlaced(i) || _c.checked ? null : () => setState(() => _c.place(i)),
                child: Text(q.pieces[i], style: textStyle),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (!_c.checked)
          FilledButton(
            key: const ValueKey('check_button'),
            onPressed: _c.isFull ? _check : null,
            child: const Text('Kiểm tra'),
          )
        else
          ExerciseFeedback(
            correct: _c.result!.isCorrect,
            explanation: q.explanationVi,
            fullSentence: _c.result!.fullSentence,
          ),
      ],
    );
  }
}
