import 'package:flutter/material.dart';

import '../../../data/exam/exam_engine.dart';

/// Lưới số câu của phần đang làm: câu đã trả lời tô đặc, câu Flag có cờ cam, câu hiện tại viền đậm.
class QuestionGrid extends StatelessWidget {
  const QuestionGrid({super.key, required this.engine, required this.onTap});

  final ExamEngine engine;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final qs = engine.currentQuestions;
    final current = engine.currentQuestion?.uid;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < qs.length; i++)
          _cell(
            key: ValueKey('grid_$i'),
            label: '${i + 1}',
            answered: engine.isAnswered(qs[i].uid),
            flagged: engine.isFlagged(qs[i].uid),
            isCurrent: qs[i].uid == current,
            scheme: scheme,
            onTap: () => onTap(qs[i].uid),
          ),
      ],
    );
  }

  Widget _cell({
    required Key key,
    required String label,
    required bool answered,
    required bool flagged,
    required bool isCurrent,
    required ColorScheme scheme,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: answered ? scheme.primaryContainer : null,
          border: Border.all(color: isCurrent ? scheme.primary : scheme.outlineVariant, width: isCurrent ? 3 : 1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
            if (flagged) const Positioned(top: 0, right: 0, child: Icon(Icons.flag, size: 16, color: Colors.orange)),
          ],
        ),
      ),
    );
  }
}
