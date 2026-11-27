import 'package:flutter/material.dart';

import '../../../../data/content/study_models.dart';
import '../../learn_widgets.dart';
import '../grammar_tabs.dart';
import 'morph_box.dart';

/// Bước 2 "Giải mã": công thức + giải thích, hộp biến đổi từng bước, ví dụ tô màu cụm ngữ pháp, hộp ❌/✅.
class DecodeStep extends StatelessWidget {
  const DecodeStep({super.key, required this.item});

  final GrammarItem item;

  @override
  Widget build(BuildContext context) {
    final extras = item.extras;
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ...grammarQuickChildren(context, item),
        if (extras != null && extras.morphSteps.isNotEmpty) ...[
          const SizedBox(height: 16),
          MorphBox(chains: extras.morphSteps),
        ],
        if (item.examples.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Ví dụ', style: t.titleMedium),
          for (final e in item.examples)
            ExampleTile(example: e, mediaDir: item.mediaDir, grammarPattern: item.row.pattern),
        ],
        if (extras != null && extras.commonMistakes.isNotEmpty) ...[
          const SizedBox(height: 16),
          MistakesBox(mistakes: extras.commonMistakes),
        ],
      ],
    );
  }
}
