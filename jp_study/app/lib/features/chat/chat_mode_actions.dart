import 'package:flutter/material.dart';

/// Thanh nút của Sentence Coach: "Mục tiếp theo".
class CoachActionBar extends StatelessWidget {
  const CoachActionBar({super.key, required this.enabled, required this.onNext});

  final bool enabled;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: const ValueKey('coach_next'),
          onPressed: enabled ? onNext : null,
          icon: const Icon(Icons.skip_next),
          label: const Text('Mục tiếp theo'),
        ),
      ),
    );
  }
}

/// Thanh nút của Kaiwa: "Gợi ý câu tiếp" và "Kết thúc & nhận xét".
class KaiwaActionBar extends StatelessWidget {
  const KaiwaActionBar({super.key, required this.enabled, required this.onHint, required this.onFinish});

  final bool enabled;
  final VoidCallback onHint, onFinish;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Wrap(
        spacing: 8,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('kaiwa_hint'),
            onPressed: enabled ? onHint : null,
            icon: const Icon(Icons.lightbulb_outline),
            label: const Text('Gợi ý câu tiếp'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('kaiwa_finish'),
            onPressed: enabled ? onFinish : null,
            icon: const Icon(Icons.flag_outlined),
            label: const Text('Kết thúc & nhận xét'),
          ),
        ],
      ),
    );
  }
}
