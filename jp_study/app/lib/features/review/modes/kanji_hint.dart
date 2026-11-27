import 'package:flutter/material.dart';

import '../../../data/content/study_models.dart';

/// Gợi ý 2 lớp cho thẻ Kanji (M7.4), dùng được trước khi lật: lần 1 = bộ thủ + Hán-Việt, lần 2 = mẹo nhớ.
/// Dùng gợi ý không chặn chấm điểm, chỉ hiện nhãn "Đã gợi ý". Lớp nào không có dữ liệu thì bị bỏ.
class KanjiHintBox extends StatefulWidget {
  const KanjiHintBox({super.key, required this.kanji, required this.revealed});

  final KanjiItem kanji;
  final bool revealed;

  @override
  State<KanjiHintBox> createState() => _KanjiHintBoxState();
}

class _KanjiHintBoxState extends State<KanjiHintBox> {
  int _shown = 0;

  /// Nội dung các lớp gợi ý theo thứ tự, bỏ lớp rỗng.
  List<Widget> _layers() {
    final k = widget.kanji;
    final first = [
      if (k.radicals.isNotEmpty) 'Bộ thủ: ${k.radicals.join('・')}',
      if (k.row.hanViet != null && k.row.hanViet!.isNotEmpty) 'Hán Việt: ${k.row.hanViet}',
    ];
    final mnemonic = k.row.mnemonicVi;
    return [
      if (first.isNotEmpty) Text(first.join('\n'), key: const ValueKey('hint_1'), textAlign: TextAlign.center),
      if (mnemonic != null && mnemonic.isNotEmpty)
        Text(mnemonic, key: const ValueKey('hint_2'), textAlign: TextAlign.center),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final layers = _layers();
    if (layers.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    if (widget.revealed) {
      // Đáp án đã hiện (có cả mẹo nhớ) → chỉ ghi nhãn nếu đã dùng gợi ý.
      return _shown == 0
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Đã gợi ý',
                key: const ValueKey('hint_used'),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.outline),
              ),
            );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          for (var i = 0; i < _shown; i++) layers[i],
          if (_shown < layers.length)
            TextButton.icon(
              key: const ValueKey('kanji_hint'),
              onPressed: () => setState(() => _shown++),
              icon: const Icon(Icons.lightbulb_outline),
              label: Text(_shown == 0 ? 'Gợi ý' : 'Gợi ý thêm'),
            ),
        ],
      ),
    );
  }
}
