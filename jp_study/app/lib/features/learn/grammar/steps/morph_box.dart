import 'package:flutter/material.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../../../core/widgets/ruby_text.dart';

/// Hộp "Biến đổi từng bước": chọn một chuỗi biến đổi, bấm "Bước tiếp" để hiện dần từng dạng (vd 食べる → 食べない → …).
class MorphBox extends StatefulWidget {
  const MorphBox({super.key, required this.chains});

  final List<MorphChain> chains;

  @override
  State<MorphBox> createState() => _MorphBoxState();
}

class _MorphBoxState extends State<MorphBox> {
  var _chain = 0;
  var _step = 0; // chỉ số bước đang hiện (các bước 0.._step đều hiện)

  MorphChain get _current => widget.chains[_chain.clamp(0, widget.chains.length - 1)];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final steps = _current.steps;
    final last = _step >= steps.length - 1;
    final t = Theme.of(context).textTheme;
    return Container(
      key: const ValueKey('morph_box'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Biến đổi từng bước', style: t.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          if (widget.chains.length > 1) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < widget.chains.length; i++)
                  ChoiceChip(
                    key: ValueKey('morph_chain_$i'),
                    label: Text(widget.chains[i].label),
                    selected: i == _chain,
                    onSelected: (_) => setState(() {
                      _chain = i;
                      _step = 0;
                    }),
                  ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 4),
            Text(_current.label, style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 0; i <= _step && i < steps.length; i++) ...[
                if (i > 0) Icon(Icons.arrow_forward, size: 18, color: scheme.onSurfaceVariant),
                Container(
                  key: ValueKey('morph_step_$i'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: i == _step ? scheme.primaryContainer : scheme.surface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: RubyText(
                    steps[i],
                    style: t.titleMedium?.copyWith(color: i == _step ? scheme.onPrimaryContainer : null),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Bước ${_step + 1}/${steps.length}', style: TextStyle(color: scheme.onSurfaceVariant)),
              const Spacer(),
              if (last)
                TextButton(
                  key: const ValueKey('morph_reset'),
                  onPressed: () => setState(() => _step = 0),
                  child: const Text('Xem lại'),
                )
              else
                FilledButton.tonal(
                  key: const ValueKey('morph_next'),
                  onPressed: () => setState(() => _step++),
                  child: const Text('Bước tiếp'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Hộp "Cạm bẫy hay sai": mỗi mục có câu sai ❌, câu đúng ✅ và lý do.
class MistakesBox extends StatelessWidget {
  const MistakesBox({super.key, required this.mistakes});

  final List<CommonMistake> mistakes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    Widget line(Key key, IconData icon, Color bg, Color fg, String jp) => Container(
      key: key,
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          Icon(icon, color: fg, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: RubyText(jp, style: t.titleMedium?.copyWith(color: fg)),
          ),
        ],
      ),
    );
    return Column(
      key: const ValueKey('mistakes_box'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Cạm bẫy hay sai', style: t.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        for (var i = 0; i < mistakes.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                line(
                  ValueKey('mistake_wrong_$i'),
                  Icons.cancel,
                  scheme.errorContainer,
                  scheme.onErrorContainer,
                  mistakes[i].wrongJp,
                ),
                const SizedBox(height: 4),
                line(
                  ValueKey('mistake_right_$i'),
                  Icons.check_circle,
                  scheme.primaryContainer,
                  scheme.onPrimaryContainer,
                  mistakes[i].rightJp,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                  child: Text(mistakes[i].reasonVi, style: TextStyle(color: scheme.onSurfaceVariant)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
