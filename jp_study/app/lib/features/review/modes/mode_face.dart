import 'package:flutter/material.dart';

import '../../../data/srs/review_mode.dart';

/// Khung chung của một thẻ ôn: nhãn chế độ (nếu không phải lật thẻ), mặt trước, và mặt sau khi đã hiện đáp án.
/// Giữ `ValueKey('card_back')` cho mặt sau như trước M7.
class ModeFace extends StatelessWidget {
  const ModeFace({super.key, required this.front, required this.back, required this.revealed, this.mode});

  final Widget front;
  final List<Widget> back;
  final bool revealed;
  final ReviewMode? mode;

  @override
  Widget build(BuildContext context) {
    final label = mode;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null && label != ReviewMode.flip) ...[ModeLabel(label), const SizedBox(height: 12)],
        front,
        if (revealed) ...[
          const Divider(height: 32),
          Column(key: const ValueKey('card_back'), spacing: 6, children: back),
        ],
      ],
    );
  }
}

/// Nhãn nhỏ cho biết thẻ đang hỏi kiểu nào (Điền khuyết / Nghe / Gõ kana).
class ModeLabel extends StatelessWidget {
  const ModeLabel(this.mode, {super.key});

  final ReviewMode mode;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: Text(
          mode.label,
          key: const ValueKey('mode_label'),
          style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSecondaryContainer),
        ),
      ),
    );
  }
}

class MissingFace extends StatelessWidget {
  const MissingFace({super.key});

  @override
  Widget build(BuildContext context) => const Text('Nội dung không còn');
}
