import 'package:flutter/material.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../core/widgets/ruby_text.dart';
import '../../data/grammar/drill_controllers.dart';
import '../../data/grammar/grammar_drill_ref.dart';
import 'exercise_widgets.dart';

const _chunkStyle = TextStyle(fontSize: 20);

/// Nhãn ngắn của từng kiểu drill (tiêu đề phía trên đề).
String drillTitle(MiniDrill d) => switch (d) {
  BuildDrill() => 'Xếp câu',
  ClozeDrill() => 'Điền vào chỗ trống',
  SpotErrorDrill() => 'Tìm lỗi sai',
};

/// Một mini-drill của mẫu ngữ pháp (M10.5): chọn widget theo kiểu, báo kết quả qua [onAnswered].
class DrillExercise extends StatelessWidget {
  const DrillExercise({super.key, required this.drillRef, required this.onAnswered});

  final GrammarDrillRef drillRef;
  final ValueChanged<bool> onAnswered;

  @override
  Widget build(BuildContext context) {
    final d = drillRef.drill;
    final body = switch (d) {
      BuildDrill() => BuildDrillWidget(ref: drillRef, drill: d, onAnswered: onAnswered),
      ClozeDrill() => ClozeDrillWidget(drill: d, onAnswered: onAnswered),
      SpotErrorDrill() => SpotErrorDrillWidget(ref: drillRef, onAnswered: onAnswered),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          drillTitle(d),
          key: ValueKey('drill_title_${d.type}'),
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary),
        ),
        const SizedBox(height: 8),
        body,
      ],
    );
  }
}

/// `build`: chạm mảnh (đã trộn) để xếp thành câu, chạm mảnh đã xếp để gỡ, "Kiểm tra".
class BuildDrillWidget extends StatefulWidget {
  const BuildDrillWidget({super.key, required this.ref, required this.drill, required this.onAnswered});

  final GrammarDrillRef ref;
  final BuildDrill drill;
  final ValueChanged<bool> onAnswered;

  @override
  State<BuildDrillWidget> createState() => _BuildDrillWidgetState();
}

class _BuildDrillWidgetState extends State<BuildDrillWidget> {
  late final BuildDrillController _c = BuildDrillController(widget.drill, widget.ref.uid);

  void _check() {
    final ok = _c.check();
    if (ok == null) return;
    setState(() {});
    widget.onAnswered(ok);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final chunks = widget.drill.chunks;
    final result = _c.result;
    return Column(
      key: const ValueKey('drill_build'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.drill.vi, key: const ValueKey('drill_build_vi'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outline),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var pos = 0; pos < _c.placed.length; pos++)
                InkWell(
                  key: ValueKey('drill_slot_$pos'),
                  onTap: _c.checked ? null : () => setState(() => _c.removeAt(pos)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: result == null
                          ? scheme.secondaryContainer
                          : result
                          ? scheme.primaryContainer
                          : scheme.errorContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: RubyText(chunks[_c.placed[pos]], style: _chunkStyle),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final i in _c.displayOrder)
              FilledButton.tonal(
                key: ValueKey('drill_piece_$i'),
                onPressed: _c.isPlaced(i) || _c.checked ? null : () => setState(() => _c.place(i)),
                child: RubyText(chunks[i], style: _chunkStyle),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (!_c.checked)
          Row(
            children: [
              OutlinedButton(
                key: const ValueKey('drill_clear'),
                onPressed: _c.placed.isEmpty ? null : () => setState(_c.clear),
                child: const Text('Xoá'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('drill_check'),
                  onPressed: _c.isFull ? _check : null,
                  child: const Text('Kiểm tra'),
                ),
              ),
            ],
          )
        else
          ExerciseFeedback(correct: result!, explanation: widget.drill.explanationVi, fullSentence: _c.fullSentence),
      ],
    );
  }
}

/// `cloze`: câu có chỗ trống + các lựa chọn, chạm một lựa chọn để chấm ngay.
class ClozeDrillWidget extends StatefulWidget {
  const ClozeDrillWidget({super.key, required this.drill, required this.onAnswered});

  final ClozeDrill drill;
  final ValueChanged<bool> onAnswered;

  @override
  State<ClozeDrillWidget> createState() => _ClozeDrillWidgetState();
}

class _ClozeDrillWidgetState extends State<ClozeDrillWidget> {
  late final ClozeDrillController _c = ClozeDrillController(widget.drill);

  void _pick(int i) {
    if (_c.select(i)) {
      setState(() {});
      widget.onAnswered(_c.isCorrect);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.drill;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      key: const ValueKey('drill_cloze'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RubyText(d.promptJp, style: Theme.of(context).textTheme.titleLarge),
        if (d.hintVi != null && d.hintVi!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            d.hintVi!,
            key: const ValueKey('drill_cloze_hint'),
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
        const SizedBox(height: 16),
        for (var i = 0; i < d.options.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: OutlinedButton(
              key: ValueKey('drill_option_$i'),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.all(14),
                backgroundColor: !_c.answered
                    ? null
                    : i == d.correctIndex
                    ? scheme.primaryContainer
                    : i == _c.selected
                    ? scheme.errorContainer
                    : null,
              ),
              onPressed: _c.answered ? null : () => _pick(i),
              child: RubyText(d.options[i], style: _chunkStyle),
            ),
          ),
        if (_c.answered) ...[
          const SizedBox(height: 12),
          ExerciseFeedback(correct: _c.isCorrect, explanation: d.explanationVi),
        ],
      ],
    );
  }
}

/// `spot_error`: chạm mảnh cho là sai, rồi chọn cách sửa trong 4 lựa chọn.
class SpotErrorDrillWidget extends StatefulWidget {
  const SpotErrorDrillWidget({super.key, required this.ref, required this.onAnswered});

  final GrammarDrillRef ref;
  final ValueChanged<bool> onAnswered;

  @override
  State<SpotErrorDrillWidget> createState() => _SpotErrorDrillWidgetState();
}

class _SpotErrorDrillWidgetState extends State<SpotErrorDrillWidget> {
  late final SpotErrorController _c = SpotErrorController(widget.ref);

  void _fix(int i) {
    if (_c.pickFix(i)) {
      setState(() {});
      widget.onAnswered(_c.result!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _c.drill;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      key: const ValueKey('drill_spot'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Câu này có một chỗ sai. Chạm vào chỗ sai:', style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < d.sentenceChunks.length; i++)
              InkWell(
                key: ValueKey('drill_chunk_$i'),
                onTap: _c.checked ? null : () => setState(() => _c.pickChunk(i)),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _chunkColor(scheme, i),
                    border: Border.all(color: _c.chunk == i ? scheme.primary : scheme.outlineVariant),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: RubyText(d.sentenceChunks[i], style: _chunkStyle),
                ),
              ),
          ],
        ),
        if (_c.chunk != null) ...[
          const SizedBox(height: 16),
          const Text('Sửa lại thành:'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var j = 0; j < _c.options.length; j++)
                OutlinedButton(
                  key: ValueKey('drill_fix_$j'),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: !_c.checked
                        ? null
                        : _c.options[j] == d.correction
                        ? scheme.primaryContainer
                        : j == _c.fix
                        ? scheme.errorContainer
                        : null,
                  ),
                  onPressed: _c.checked ? null : () => _fix(j),
                  child: RubyText(_c.options[j], style: _chunkStyle),
                ),
            ],
          ),
        ],
        if (_c.checked) ...[
          const SizedBox(height: 12),
          ExerciseFeedback(correct: _c.result!, explanation: d.explanationVi, fullSentence: _c.correctedSentence),
        ],
      ],
    );
  }

  /// Sau khi chấm: tô mảnh sai thật; trước đó: tô mảnh đang chọn.
  Color? _chunkColor(ColorScheme scheme, int i) {
    if (_c.checked) {
      if (i == _c.drill.errorIndex) return scheme.errorContainer;
      return null;
    }
    return _c.chunk == i ? scheme.secondaryContainer : null;
  }
}
