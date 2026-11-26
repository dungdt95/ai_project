import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/providers.dart';
import '../../core/widgets/ruby_text.dart';
import '../../data/exam/exam_answers.dart';
import '../exercises/exercise_controllers.dart' show StarOrderController;
import '../exercises/exercise_widgets.dart' show ExerciseFeedback;
import 'exam_room_controller.dart';
import 'widgets/choice_widgets.dart';
import 'widgets/listening_panel.dart';
import 'widgets/resizable_split.dart';

/// Nội dung một câu trong phòng thi (không chấm ngay). [revealed] (chỉ Luyện tập) tô đúng/sai + giải thích.
class ExamQuestionPane extends StatelessWidget {
  const ExamQuestionPane({super.key, required this.room, required this.question, required this.revealed});

  final ExamRoomController room;
  final Question question;
  final bool revealed;

  @override
  Widget build(BuildContext context) {
    final q = question;
    final raw = room.engine.answerOf(q.uid);
    final can = room.engine.canInteract(q.uid);
    final chosen = ExamAnswers.chosen(q, raw);
    final correct = revealed ? q.correctAnswer : null;

    Widget choices(List<String> options) => McqChoices(
      options: options,
      selected: chosen,
      correctIndex: correct,
      enabled: can,
      onSelect: (i) => room.answerChoice(q.uid, i),
    );
    final prompt = switch (q) {
      McqQuestion() => RubyText(q.promptJp, style: Theme.of(context).textTheme.titleLarge),
      ReadingMcqQuestion() => RubyText(q.promptJp, style: Theme.of(context).textTheme.titleLarge),
      _ => null,
    };
    final feedback = revealed
        ? ExerciseFeedback(
            correct: ExamAnswers.isCorrect(q, raw),
            explanation: q.explanationVi,
            fullSentence: q is StarOrderQuestion ? StarOrderController(q).fullSentence : null,
          )
        : null;

    Widget scroll(List<Widget> children) => ListView(padding: const EdgeInsets.all(16), children: children);

    switch (q) {
      case McqQuestion():
        return scroll([prompt!, const SizedBox(height: 16), choices(q.options), ?feedback]);
      case StarOrderQuestion():
        return scroll([
          StarOrderBoard(
            question: q,
            slots: StarOrderBoard.slotsFor(q, raw),
            enabled: can,
            onChanged: (s) => room.setStarSlots(q.uid, s),
          ),
          if (feedback != null) ...[const SizedBox(height: 16), feedback],
        ]);
      case ReadingMcqQuestion():
        final passage = room.data.passages[q.passageUid];
        return ResizableSplit(
          first: _PassagePane(text: passage?.textJp ?? '(Không tìm thấy đoạn văn)'),
          second: scroll([prompt!, const SizedBox(height: 16), choices(q.options), ?feedback]),
        );
      case ListeningMcqQuestion():
        return scroll([
          ListeningPanel(key: ValueKey('listen_${q.uid}'), room: room, question: q),
          const SizedBox(height: 16),
          choices(q.options),
          ?feedback,
        ]);
    }
  }
}

/// Đoạn văn dùng chung cho các câu cùng `passage_uid`, có công tắc bật/tắt furigana riêng.
class _PassagePane extends ConsumerStatefulWidget {
  const _PassagePane({required this.text});

  final String text;

  @override
  ConsumerState<_PassagePane> createState() => _PassagePaneState();
}

class _PassagePaneState extends ConsumerState<_PassagePane> {
  bool? _furigana; // null = theo cài đặt chung

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('passage_pane'),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
            child: Row(
              children: [
                Text('Đoạn văn', style: Theme.of(context).textTheme.labelLarge),
                const Spacer(),
                const Text('Furigana'),
                Switch(
                  key: const ValueKey('passage_furigana'),
                  value: _furigana ?? ref.watch(settingsProvider.select((s) => s.showFurigana)),
                  onChanged: (v) => setState(() => _furigana = v),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: RubyText(widget.text, showFurigana: _furigana, style: const TextStyle(fontSize: 20)),
            ),
          ),
        ],
      ),
    );
  }
}
