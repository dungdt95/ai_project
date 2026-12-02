import 'package:flutter/material.dart';

import '../../../../data/content/study_models.dart';
import 'compare_step.dart';
import 'decode_step.dart';
import 'dialogue_step.dart';
import 'practice_step.dart';

/// Bốn bước của luồng học ngữ pháp M10.
enum GrammarStep {
  dialogue('Tình huống'),
  decode('Giải mã'),
  compare('So sánh'),
  practice('Luyện nhanh');

  const GrammarStep(this.title);
  final String title;
}

/// Các bước có dữ liệu của [item]: bỏ "Tình huống" khi không có hội thoại, bỏ "So sánh" khi không có `compare_notes`.
/// "Giải mã" và "Luyện nhanh" luôn có (lùi về nội dung cơ bản, không màn trắng).
List<GrammarStep> grammarStepsFor(GrammarItem item) {
  final extras = item.extras;
  final compare = item.row.compareNotes;
  return [
    if (extras != null && extras.dialogue.isNotEmpty) GrammarStep.dialogue,
    GrammarStep.decode,
    if (compare != null && compare.trim().isNotEmpty) GrammarStep.compare,
    GrammarStep.practice,
  ];
}

/// Học một mẫu ngữ pháp theo 4 bước (Stepper ngang) khi mẫu có trường mở rộng (`item.extras != null`).
class GrammarStepsView extends StatefulWidget {
  const GrammarStepsView({super.key, required this.item});

  final GrammarItem item;

  @override
  State<GrammarStepsView> createState() => _GrammarStepsViewState();
}

class _GrammarStepsViewState extends State<GrammarStepsView> {
  final _controller = PageController();
  late final List<GrammarStep> _steps = grammarStepsFor(widget.item);
  var _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (i < 0 || i >= _steps.length) return;
    setState(() => _index = i);
    _controller.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Widget _page(GrammarStep s) {
    final item = widget.item;
    return switch (s) {
      GrammarStep.dialogue => DialogueStep(item: item, lines: item.extras!.dialogue),
      GrammarStep.decode => DecodeStep(item: item),
      GrammarStep.compare => CompareStep(notes: item.row.compareNotes!),
      GrammarStep.practice => PracticeStep(grammarUid: item.row.uid, extras: item.extras),
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Row(
            children: [
              for (var i = 0; i < _steps.length; i++)
                Expanded(
                  child: InkWell(
                    key: ValueKey('grammar_step_${_steps[i].name}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _go(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: i == _index ? scheme.primary : scheme.surfaceContainerHighest,
                            foregroundColor: i == _index ? scheme.onPrimary : scheme.onSurfaceVariant,
                            child: Text('${i + 1}'),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _steps[i].title,
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: i == _index ? scheme.primary : scheme.onSurfaceVariant,
                              fontWeight: i == _index ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: PageView(
            key: const ValueKey('grammar_steps_pages'),
            controller: _controller,
            physics: const NeverScrollableScrollPhysics(), // chuyển bước bằng nút/chip, tránh đụng thao tác kéo-chạm trong drill
            onPageChanged: (i) => setState(() => _index = i),
            children: [for (final s in _steps) _page(s)],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(
            children: [
              OutlinedButton(
                key: const ValueKey('grammar_step_prev'),
                onPressed: _index == 0 ? null : () => _go(_index - 1),
                child: const Text('Quay lại'),
              ),
              const Spacer(),
              FilledButton(
                key: const ValueKey('grammar_step_next'),
                onPressed: _index >= _steps.length - 1 ? null : () => _go(_index + 1),
                child: Text(_index >= _steps.length - 2 && _index < _steps.length - 1 ? 'Luyện nhanh' : 'Tiếp'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
