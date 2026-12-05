import 'package:flutter/material.dart';

import '../../models/category.dart';

typedef AnswerChanged = void Function(
  String questionId,
  Object? value, {
  bool debounce,
});

/// Phần câu hỏi ngữ cảnh sinh từ JSON (gập/mở, mọi câu đều tuỳ chọn).
class QuestionsSection extends StatelessWidget {
  const QuestionsSection({
    super.key,
    required this.questions,
    required this.answers,
    required this.onChanged,
  });

  final List<Question> questions;
  final Map<String, Object?> answers;
  final AnswerChanged onChanged;

  @override
  Widget build(BuildContext context) {
    if (questions.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final answered = questions.where((q) => answers.containsKey(q.id)).length;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const Key('questions_tile'),
        shape: const Border(),
        collapsedShape: const Border(),
        title: const Text('Câu hỏi bổ sung (tuỳ chọn)'),
        subtitle: Text('Đã trả lời $answered/${questions.length}'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Trả lời càng nhiều, nhận xét càng sát thực tế. Bạn có thể bỏ qua.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final q in questions)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _QuestionField(
                question: q,
                value: answers[q.id],
                onChanged: onChanged,
              ),
            ),
        ],
      ),
    );
  }
}

class _QuestionField extends StatelessWidget {
  const _QuestionField({
    required this.question,
    required this.value,
    required this.onChanged,
  });

  final Question question;
  final Object? value;
  final AnswerChanged onChanged;

  @override
  Widget build(BuildContext context) {
    final q = question;
    switch (q.type) {
      case QuestionType.bool:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(q.label),
          value: value == true,
          onChanged: (v) => onChanged(q.id, v),
        );
      case QuestionType.text:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(q.label),
            const SizedBox(height: 6),
            _TextAnswer(
              initial: value is String ? value as String : '',
              onChanged: (v) => onChanged(q.id, v, debounce: true),
            ),
          ],
        );
      case QuestionType.choice:
        return _Label(
          label: q.label,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final o in q.options)
                ChoiceChip(
                  label: Text(o),
                  selected: value == o,
                  // Chạm lại ô đang chọn để bỏ chọn.
                  onSelected: (s) => onChanged(q.id, s ? o : null),
                ),
            ],
          ),
        );
      case QuestionType.multi:
        final selected = value is List
            ? List<String>.from(value as List)
            : <String>[];
        return _Label(
          label: q.label,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final o in q.options)
                FilterChip(
                  label: Text(o),
                  selected: selected.contains(o),
                  onSelected: (s) {
                    final next = [...selected];
                    s ? next.add(o) : next.remove(o);
                    onChanged(q.id, next);
                  },
                ),
            ],
          ),
        );
    }
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [Text(label), const SizedBox(height: 6), child],
  );
}

class _TextAnswer extends StatefulWidget {
  const _TextAnswer({required this.initial, required this.onChanged});

  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<_TextAnswer> createState() => _TextAnswerState();
}

class _TextAnswerState extends State<_TextAnswer> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      minLines: 1,
      maxLines: 3,
      textInputAction: TextInputAction.done,
      decoration: const InputDecoration(
        hintText: 'Nhập câu trả lời (tuỳ chọn)',
        border: OutlineInputBorder(),
        isDense: true,
      ),
      onChanged: widget.onChanged,
    );
  }
}
