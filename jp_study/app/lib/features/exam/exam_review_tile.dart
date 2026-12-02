import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/providers.dart';
import '../../core/widgets/ruby_text.dart';
import '../../data/exam/exam_answers.dart';
import '../../data/exam/exam_data.dart';
import '../../data/chat/chat_context_ref.dart';
import '../chat/chat_launcher.dart';
import '../exercises/exercise_controllers.dart' show StarOrderController;
import '../exercises/exercise_widgets.dart' show ExerciseFeedback;
import 'widgets/choice_widgets.dart';

/// Xem lại một câu sau khi thi: đáp án đã chọn/đúng, giải thích; câu nghe có script và nghe lại.
class ExamReviewTile extends ConsumerWidget {
  const ExamReviewTile({
    super.key,
    required this.data,
    required this.question,
    required this.raw,
    required this.number,
  });

  final ExamData data;
  final Question question;
  final Object? raw;
  final int number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = question;
    final ok = ExamAnswers.isCorrect(q, raw);
    final answered = ExamAnswers.isAnswered(q, raw);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: ExpansionTile(
        key: ValueKey('review_${q.uid}'),
        leading: Icon(ok ? Icons.check_circle : Icons.cancel, color: ok ? Colors.green : scheme.error),
        title: Text('Câu $number · ${_title(q)}', maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(ok ? 'Đúng' : (answered ? 'Sai' : 'Bỏ trống (tính là sai)')),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._body(context, ref),
          const SizedBox(height: 8),
          ExerciseFeedback(
            correct: ok,
            explanation: q.explanationVi,
            fullSentence: q is StarOrderQuestion ? StarOrderController(q).fullSentence : null,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: AskSenseiButton(
              key: ValueKey('ask_sensei_${q.uid}'),
              target: ChatContextRef.question(q.uid, chosen: ExamAnswers.chosen(q, raw)),
              what: 'câu $number',
            ),
          ),
        ],
      ),
    );
  }

  static String _title(Question q) => switch (q) {
    McqQuestion() => q.promptJp.replaceAll(RegExp(r'\{([^|}]*)\|[^}]*\}'), r'$1'),
    ReadingMcqQuestion() => q.promptJp.replaceAll(RegExp(r'\{([^|}]*)\|[^}]*\}'), r'$1'),
    StarOrderQuestion() => '${q.promptPrefix}＿＿＿＿${q.promptSuffix}',
    ListeningMcqQuestion() => 'Nghe hiểu',
  };

  List<Widget> _body(BuildContext context, WidgetRef ref) {
    final q = question;
    final chosen = ExamAnswers.chosen(q, raw);
    Widget choices(List<String> options) =>
        McqChoices(options: options, selected: chosen, correctIndex: q.correctAnswer, onSelect: null);
    switch (q) {
      case McqQuestion():
        return [
          RubyText(q.promptJp, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          choices(q.options),
        ];
      case ReadingMcqQuestion():
        final passage = data.passages[q.passageUid];
        return [
          if (passage != null) ...[
            Text('Đoạn văn', style: Theme.of(context).textTheme.labelLarge),
            RubyText(passage.textJp, style: const TextStyle(fontSize: 18)),
            if (passage.textVi != null) Text(passage.textVi!, style: Theme.of(context).textTheme.bodySmall),
            const Divider(),
          ],
          RubyText(q.promptJp, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          choices(q.options),
        ];
      case StarOrderQuestion():
        final slots = StarOrderBoard.slotsFor(q, raw);
        return [
          Text(
            'Bạn xếp: ${q.promptPrefix}${slots.map((s) => s == null ? '＿' : q.pieces[s]).join(' ')}${q.promptSuffix}',
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 4),
          Text(
            chosen == null
                ? 'Ô ★: bạn chưa chọn.'
                : 'Ô ★: bạn chọn 「${q.pieces[chosen]}」, đáp án 「${q.pieces[q.correctAnswer]}」.',
          ),
        ];
      case ListeningMcqQuestion():
        return [
          OutlinedButton.icon(
            key: ValueKey('replay_${q.uid}'),
            onPressed: () async {
              final err = await ref.read(packAudioPlayerProvider).play(data.mediaDir, q.audioRef);
              if (err != null && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
              }
            },
            icon: const Icon(Icons.volume_up_outlined),
            label: const Text('Nghe lại'),
          ),
          const SizedBox(height: 8),
          choices(q.options),
          const Divider(),
          RubyText(q.scriptJp, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 4),
          Text(q.scriptVi),
        ];
    }
  }
}
