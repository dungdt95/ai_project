import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/m5_providers.dart';
import '../../../app/providers.dart';
import '../../../core/widgets/ruby_text.dart';
import '../../../data/srs/review_mode.dart';
import '../../../data/srs/review_service.dart';
import 'card_back.dart';
import 'kanji_hint.dart';
import 'mode_face.dart';

/// Chế độ lật thẻ (mặc định và chế độ lùi về): mặt trước chỉ từ/chữ/mẫu, mặt sau là đáp án.
/// Thẻ Kanji có thêm gợi ý 2 lớp trước khi lật.
class FlipModeFace extends ConsumerWidget {
  const FlipModeFace({super.key, required this.entry, required this.revealed});

  final ReviewEntry entry;
  final bool revealed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final big = Theme.of(context).textTheme.displaySmall;
    switch (entry.type) {
      case 'vocab':
        final v = ref.watch(vocabProvider(entry.uid)).asData?.value;
        if (v == null) return const MissingFace();
        return ModeFace(
          mode: ReviewMode.flip,
          front: Text(v.row.word, key: const ValueKey('card_front'), style: big),
          back: vocabBack(context, v),
          revealed: revealed,
        );
      case 'kanji':
        final k = ref.watch(kanjiProvider(entry.uid)).asData?.value;
        if (k == null) return const MissingFace();
        return ModeFace(
          mode: ReviewMode.flip,
          front: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(k.row.character, key: const ValueKey('card_front'), style: big),
              KanjiHintBox(kanji: k, revealed: revealed),
            ],
          ),
          back: kanjiBack(context, k),
          revealed: revealed,
        );
      case 'grammar':
        final g = ref.watch(grammarProvider(entry.uid)).asData?.value;
        if (g == null) return const MissingFace();
        return ModeFace(
          mode: ReviewMode.flip,
          front: RubyText(g.row.pattern, key: const ValueKey('card_front'), style: big),
          back: grammarBack(context, g),
          revealed: revealed,
        );
      case 'note':
        final n = ref.watch(personalNoteProvider(entry.uid)).asData?.value;
        if (n == null) return const MissingFace();
        return ModeFace(
          mode: ReviewMode.flip,
          front: Text(n.title, key: const ValueKey('card_front'), style: big),
          back: noteBack(context, n),
          revealed: revealed,
        );
      default:
        return const MissingFace();
    }
  }
}
