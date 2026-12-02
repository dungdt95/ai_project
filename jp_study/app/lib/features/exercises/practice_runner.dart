import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/m6_providers.dart';
import '../../data/gamification/combo_tracker.dart';
import '../../data/grammar/grammar_drill_ref.dart';
import '../../data/chat/chat_context_ref.dart';
import '../chat/chat_launcher.dart';
import '../widgets/combo_badge.dart';
import 'exercise_controllers.dart';
import 'exercise_widgets.dart';
import 'grammar_drill_widgets.dart';

/// Một mục luyện tập: câu hỏi của gói hoặc mini-drill của mẫu ngữ pháp (M10).
sealed class PracticeItem {
  const PracticeItem();

  /// uid dùng cho Sổ lỗi sai (`<uid câu hỏi>` hoặc `drill:<grammar_uid>:<index>`).
  String get uid;

  /// Mục gốc (uid trong gói) để đẩy sang ôn tập.
  List<String> get linkedUids;
}

class QuestionItem extends PracticeItem {
  const QuestionItem(this.question);
  final Question question;

  @override
  String get uid => question.uid;
  @override
  List<String> get linkedUids => question.linkedUids;
}

class DrillItem extends PracticeItem {
  const DrillItem(this.ref);
  final GrammarDrillRef ref;

  @override
  String get uid => ref.uid;
  @override
  List<String> get linkedUids => ref.linkedUids;
}

/// Chạy một danh sách mục luyện tập: hiện từng mục, "Câu tiếp" sau khi trả lời, tổng kết cuối.
/// `ExerciseRunner` (chỉ câu hỏi) là lớp bọc mỏng quanh widget này.
class PracticeRunner extends ConsumerStatefulWidget {
  const PracticeRunner({super.key, required this.items, this.onResult});

  final List<PracticeItem> items;

  /// Gọi ngay khi một mục được chấm (trước "Câu tiếp") — dùng để ghi lỗi sai/giải quyết lỗi.
  final void Function(PracticeItem item, bool correct)? onResult;

  @override
  ConsumerState<PracticeRunner> createState() => _PracticeRunnerState();
}

class _PracticeRunnerState extends ConsumerState<PracticeRunner> {
  bool _pendingCorrect = false;
  var _combo = ComboTracker();
  late ExerciseSession<PracticeItem> _session = ExerciseSession(widget.items);
  bool _answered = false;

  void _onAnswered(bool correct) {
    // Mục hiện tại đã chấm; ghi kết quả khi bấm "Câu tiếp" để index không nhảy sớm.
    _pendingCorrect = correct;
    final item = _session.current;
    if (item != null) widget.onResult?.call(item, correct);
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
    _session = ExerciseSession(widget.items);
    _answered = false;
    _combo = ComboTracker();
  });

  @override
  Widget build(BuildContext context) {
    final item = _session.current;
    if (item == null) {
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
        // Key theo uid để mỗi mục có State (controller) riêng.
        switch (item) {
          DrillItem(:final ref) => DrillExercise(key: ValueKey(item.uid), drillRef: ref, onAnswered: _onAnswered),
          QuestionItem(:final question) => switch (question) {
            McqQuestion() => McqExercise(key: ValueKey(item.uid), question: question, onAnswered: _onAnswered),
            StarOrderQuestion() => StarOrderExercise(
              key: ValueKey(item.uid),
              question: question,
              onAnswered: _onAnswered,
            ),
            _ => const Text('Kiểu câu hỏi này chưa được hỗ trợ trong bài tập.'),
          },
        },
        if (_answered) ...[
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('next_button'),
            onPressed: _next,
            child: Text(last ? 'Xem kết quả' : 'Câu tiếp'),
          ),
          // Sai: hỏi Sensei đúng câu này (M12.6). Ngữ cảnh dựng lại từ uid của câu/mini-drill.
          if (!_pendingCorrect)
            Align(
              alignment: Alignment.centerLeft,
              child: AskSenseiButton(
                key: const ValueKey('ask_sensei_wrong'),
                target: ChatContextRef.question(item.uid),
                what: 'câu vừa sai',
              ),
            ),
        ],
      ],
    );
  }
}
