import 'package:flutter/material.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../../core/widgets/ruby_text.dart';
import '../../../data/exam/exam_answers.dart';

/// Các phương án mcq/reading/listening ở chế độ "chỉ chọn, không chấm ngay".
/// Chỉ tô đúng/sai khi [correctIndex] được truyền (Luyện tập bấm "Xem đáp án" hoặc màn xem lại).
class McqChoices extends StatelessWidget {
  const McqChoices({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
    this.correctIndex,
    this.enabled = true,
  });

  final List<String> options;
  final int? selected;
  final ValueChanged<int>? onSelect;
  final int? correctIndex;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < options.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: OutlinedButton(
              key: ValueKey('option_$i'),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.all(14),
                side: BorderSide(color: i == selected ? scheme.primary : scheme.outline, width: i == selected ? 2 : 1),
                backgroundColor: correctIndex != null
                    ? (i == correctIndex ? scheme.primaryContainer : (i == selected ? scheme.errorContainer : null))
                    : (i == selected ? scheme.secondaryContainer : null),
              ),
              onPressed: enabled && onSelect != null ? () => onSelect!(i) : null,
              child: Row(
                children: [
                  Text('${i + 1}.  ', style: const TextStyle(fontSize: 18)),
                  Expanded(child: RubyText(options[i], style: const TextStyle(fontSize: 18))),
                  if (i == selected) const Icon(Icons.check, size: 20),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Câu `star_order` ở chế độ chỉ chọn: chạm mảnh để đặt vào ô trống kế tiếp, chạm ô để gỡ.
/// Không có nút "Kiểm tra" — mỗi thay đổi được báo qua [onChanged].
class StarOrderBoard extends StatelessWidget {
  const StarOrderBoard({
    super.key,
    required this.question,
    required this.slots,
    required this.onChanged,
    this.enabled = true,
  });

  final StarOrderQuestion question;
  final List<int?> slots;
  final ValueChanged<List<int?>> onChanged;
  final bool enabled;

  static List<int?> slotsFor(StarOrderQuestion q, Object? raw) =>
      ExamAnswers.slots(q, raw) ?? List<int?>.filled(q.pieces.length, null);

  void _place(int piece) {
    final i = slots.indexOf(null);
    if (i < 0) return;
    onChanged([...slots]..[i] = piece);
  }

  void _remove(int slot) => onChanged([...slots]..[slot] = null);

  @override
  Widget build(BuildContext context) {
    final q = question;
    final scheme = Theme.of(context).colorScheme;
    const textStyle = TextStyle(fontSize: 20);

    Widget slot(int i) {
      final piece = slots[i];
      final isStar = i == q.starPosition;
      return InkWell(
        key: ValueKey('slot_$i'),
        onTap: enabled && piece != null ? () => _remove(i) : null,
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
              if (isStar) Text('★', style: TextStyle(color: scheme.primary, fontSize: 18)),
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
                onPressed: enabled && !slots.contains(i) && slots.contains(null) ? () => _place(i) : null,
                child: Text(q.pieces[i], style: textStyle),
              ),
          ],
        ),
      ],
    );
  }
}
