import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../app/theme.dart';
import '../../../data/media_resolver.dart';
import '../../../domain/models/quiz_models.dart';
import '../../../domain/models/video_topic.dart';
import '../../../services/audio_service.dart';
import '../widgets/choice_card.dart';
import '../widgets/pick_round_mixin.dart';
import '../widgets/shake_box.dart';

/// Cho Momo Ăn: kéo món đúng vào miệng Momo, hoặc chỉ cần chạm vào món.
class FeedMomoGame extends StatefulWidget {
  const FeedMomoGame({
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
  State<FeedMomoGame> createState() => _FeedMomoGameState();
}

class _FeedMomoGameState extends State<FeedMomoGame> with PickRoundMixin {
  static const _momoIdle = 'assets/images/common/momo_idle.png';
  static const _momoCheer = 'assets/images/common/momo_cheer.png';

  bool _hovering = false;
  String? _eatenId;

  @override
  QuizRound get quizRound => widget.round;
  @override
  AudioService get audioService => widget.audio;
  @override
  ValueChanged<RoundOutcome> get onRoundDone => widget.onDone;
  @override
  String? get introInstruction => null;
  @override
  MediaSource? audioOf(TopicWord word) =>
      widget.resolver.wordAudio(widget.topic, word);

  @override
  void onCorrectPicked(TopicWord word) {
    _eatenId = word.id;
    _hovering = false;
  }

  Widget _momo(double size) {
    final cheer = tracker.solved;
    final image = Image.asset(
      cheer ? _momoCheer : _momoIdle,
      key: Key(cheer ? 'momo_cheer' : 'momo_idle'),
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) =>
          Icon(Icons.pets_rounded, size: size * 0.7, color: AppColors.orange),
    );
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        ShakeBox(
          tick: lastWrongId != null ? wrongTick : 0,
          child: AnimatedScale(
            scale: _hovering ? 1.12 : 1,
            duration: const Duration(milliseconds: 180),
            child: image,
          ),
        ),
        if (cheer)
          Positioned(
            top: 0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Icon(
                        i.isEven ? Icons.favorite_rounded : Icons.star_rounded,
                        color: i.isEven ? AppColors.pink : AppColors.yellow,
                        size: 32,
                      )
                      .animate(delay: (i * 120).ms)
                      .slideY(begin: 0.6, end: -0.4, duration: 600.ms)
                      .fadeOut(delay: 400.ms, duration: 300.ms),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final cardSize = min(
          min((box.maxWidth - 48) / 3, 120.0),
          box.maxHeight * 0.36,
        ).clamp(64.0, 120.0);
        final momoSize = max(80.0, box.maxHeight - cardSize - 90);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    text: 'Give me ',
                    children: [
                      TextSpan(
                        text: target.text,
                        style: TextStyle(color: theme.colorScheme.primary),
                      ),
                      const TextSpan(text: '!'),
                    ],
                  ),
                  key: const Key('game_prompt'),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            Expanded(
              child: DragTarget<TopicWord>(
                key: const Key('momo_target'),
                onWillAcceptWithDetails: (_) => !inputLocked,
                onMove: (_) {
                  if (!_hovering) setState(() => _hovering = true);
                },
                onLeave: (_) {
                  if (_hovering) setState(() => _hovering = false);
                },
                onAcceptWithDetails: (d) {
                  _hovering = false;
                  pick(d.data);
                },
                builder: (context, candidate, rejected) =>
                    Center(child: _momo(momoSize)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final w in widget.round.choices)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: _food(w, cardSize),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _food(TopicWord w, double size) {
    ChoiceCard card({double? s, bool plain = false}) => ChoiceCard(
      key: plain ? null : ValueKey('choice_${w.id}'),
      topic: widget.topic,
      word: w,
      resolver: widget.resolver,
      size: s ?? size,
      onTap: plain ? null : () => pick(w),
      shakeTick: plain || lastWrongId != w.id ? 0 : wrongTick,
      glow: !plain && tracker.showHint && w.id == target.id,
      dimmed: !plain && _eatenId == w.id,
    );
    return Draggable<TopicWord>(
      data: w,
      maxSimultaneousDrags: inputLocked ? 0 : 1,
      feedback: Material(
        color: Colors.transparent,
        child: card(s: size * 1.1, plain: true),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: card(plain: true)),
      child: card(),
    );
  }
}
