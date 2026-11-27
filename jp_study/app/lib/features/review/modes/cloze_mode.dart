import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/widgets/ruby_text.dart';
import '../../../data/srs/review_card_plan.dart';
import '../../../data/srs/review_mode.dart';
import '../../../data/srs/review_service.dart';
import '../../learn/learn_widgets.dart' show AudioButton;
import 'card_back.dart';
import 'mode_face.dart';

/// Chế độ điền khuyết (M7.3): mặt trước là câu có `[ ＿＿ ]`, nghĩa câu và gợi ý xám; mặt sau tô màu đáp án.
class ClozeModeFace extends ConsumerWidget {
  const ClozeModeFace({super.key, required this.entry, required this.revealed, required this.plan});

  final ReviewEntry entry;
  final bool revealed;
  final CardPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloze = plan.cloze;
    final example = plan.clozeExample;
    if (cloze == null || example == null) return const MissingFace();
    final List<Widget> back;
    if (entry.type == 'grammar') {
      final g = ref.watch(grammarProvider(entry.uid)).asData?.value;
      if (g == null) return const MissingFace();
      back = grammarBack(context, g, withHead: true);
    } else {
      final v = ref.watch(vocabProvider(entry.uid)).asData?.value;
      if (v == null) return const MissingFace();
      back = vocabBack(context, v, withHead: true);
    }
    final scheme = Theme.of(context).colorScheme;
    final sentence = Theme.of(context).textTheme.headlineSmall;
    return ModeFace(
      mode: ReviewMode.cloze,
      revealed: revealed,
      front: Column(
        key: const ValueKey('card_front'),
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          Wrap(
            key: const ValueKey('cloze_sentence'),
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              if (cloze.before.isNotEmpty) RubyText(cloze.before, style: sentence),
              revealed
                  ? RubyText(
                      cloze.answer,
                      key: const ValueKey('cloze_answer'),
                      style: sentence?.copyWith(color: scheme.primary, fontWeight: FontWeight.bold),
                    )
                  : Text(
                      '[ ＿＿ ]',
                      key: const ValueKey('cloze_blank'),
                      style: sentence?.copyWith(color: scheme.primary, fontWeight: FontWeight.bold),
                    ),
              if (cloze.after.isNotEmpty) RubyText(cloze.after, style: sentence),
            ],
          ),
          Text(
            example.vi,
            key: const ValueKey('cloze_translation'),
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          if (plan.hint != null)
            Text(
              'Gợi ý: ${plan.hint}',
              key: const ValueKey('cloze_hint'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.outline),
              textAlign: TextAlign.center,
            ),
          if (example.audioRef != null && plan.mediaDir != null)
            AudioButton(mediaDir: plan.mediaDir!, audioRef: example.audioRef, tooltip: 'Nghe câu'),
        ],
      ),
      back: back,
    );
  }
}
