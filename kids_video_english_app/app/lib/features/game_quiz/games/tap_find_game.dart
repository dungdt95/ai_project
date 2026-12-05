import 'package:flutter/material.dart';

import '../../../data/media_resolver.dart';
import '../../../domain/models/quiz_models.dart';
import '../../../domain/models/video_topic.dart';
import '../../../services/audio_service.dart';
import '../widgets/choice_card.dart';
import '../widgets/pick_round_mixin.dart';

/// Nghe & Chạm: "Where is ...?" và 3 thẻ ảnh lớn.
class TapFindGame extends StatefulWidget {
  const TapFindGame({
    super.key,
    required this.round,
    required this.topic,
    required this.resolver,
    required this.audio,
    required this.onDone,
  });

  final QuizRound round;
  final VideoTopic topic;
  final MediaResolver resolver;
  final AudioService audio;
  final ValueChanged<RoundOutcome> onDone;

  @override
  State<TapFindGame> createState() => _TapFindGameState();
}

class _TapFindGameState extends State<TapFindGame> with PickRoundMixin {
  @override
  QuizRound get quizRound => widget.round;
  @override
  AudioService get audioService => widget.audio;
  @override
  ValueChanged<RoundOutcome> get onRoundDone => widget.onDone;
  @override
  String? get introInstruction => 'where_is';
  @override
  MediaSource? audioOf(TopicWord word) =>
      widget.resolver.wordAudio(widget.topic, word);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = ((box.maxWidth - 32 - 24) / 3)
            .clamp(64.0, 170.0)
            .clamp(0.0, (box.maxHeight - 90).clamp(64.0, 170.0));
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    text: 'Where is ',
                    children: [
                      TextSpan(
                        text: target.text,
                        style: TextStyle(color: theme.colorScheme.primary),
                      ),
                      const TextSpan(text: '?'),
                    ],
                  ),
                  key: const Key('game_prompt'),
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final w in widget.round.choices) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: ChoiceCard(
                      key: ValueKey('choice_${w.id}'),
                      topic: widget.topic,
                      word: w,
                      resolver: widget.resolver,
                      size: size,
                      onTap: () => pick(w),
                      shakeTick: lastWrongId == w.id ? wrongTick : 0,
                      glow: tracker.showHint && w.id == target.id,
                      correct: tracker.solved && w.id == target.id,
                    ),
                  ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}
