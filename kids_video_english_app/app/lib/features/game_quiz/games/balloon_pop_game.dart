import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../app/theme.dart';
import '../../../data/media_resolver.dart';
import '../../../domain/models/quiz_models.dart';
import '../../../domain/models/video_topic.dart';
import '../../../services/audio_service.dart';
import '../widgets/pick_round_mixin.dart';
import '../widgets/shake_box.dart';
import '../widgets/word_image.dart';

/// Đập Bóng Bay: 3 bóng chứa ảnh bay lên chậm (lặp vòng), chạm đúng bóng thì nổ.
class BalloonPopGame extends StatefulWidget {
  const BalloonPopGame({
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
  State<BalloonPopGame> createState() => _BalloonPopGameState();
}

class _BalloonPopGameState extends State<BalloonPopGame>
    with SingleTickerProviderStateMixin, PickRoundMixin {
  static const _colors = [AppColors.pink, AppColors.teal, AppColors.orange];

  late final AnimationController _float;
  String? _poppedId;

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
  void initState() {
    super.initState();
    _float = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  @override
  void onCorrectPicked(TopicWord word) {
    _poppedId = word.id;
    _float.stop();
    widget.audio.playSfx('tap_pop');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                text: 'Pop the ',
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
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth;
              final h = box.maxHeight;
              final bw = min(
                min(w / 3 - 12, 130.0),
                (h * 0.7 - 24) / 1.2,
              ).clamp(64.0, 130.0);
              final th = bw * 1.2 + 24;
              return AnimatedBuilder(
                animation: _float,
                builder: (context, _) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var i = 0; i < widget.round.choices.length; i++)
                      _positioned(i, widget.round.choices[i], w, h, bw, th),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _positioned(
    int i,
    TopicWord word,
    double w,
    double h,
    double bw,
    double th,
  ) {
    final p = (_float.value + i / 3) % 1;
    // Mờ dần ở hai đầu để lúc bóng quay về đáy không bị giật.
    final fade = (min(p, 1 - p) / 0.08).clamp(0.0, 1.0);
    final sway = sin((_float.value * 2 + i) * pi * 2) * 8;
    final left = w / 3 * (i + 0.5) - bw / 2 + sway;
    final top = max(0.0, h - th) * (1 - p);
    return Positioned(
      left: left,
      top: top,
      width: bw,
      height: th,
      child: Opacity(opacity: fade, child: _balloon(i, word, bw, th)),
    );
  }

  Widget _balloon(int i, TopicWord word, double bw, double th) {
    final popped = _poppedId == word.id;
    final other = _poppedId != null && !popped;
    final color = _colors[i % _colors.length];
    final glow = tracker.showHint && word.id == target.id;
    final bh = bw * 1.2;

    if (popped) {
      return Center(
        child:
            Icon(Icons.auto_awesome_rounded, size: bw, color: AppColors.yellow)
                .animate()
                .scale(
                  begin: const Offset(0.4, 0.4),
                  end: const Offset(1.4, 1.4),
                  duration: 350.ms,
                )
                .fadeOut(delay: 500.ms, duration: 300.ms),
      );
    }

    Widget body = Container(
      width: bw,
      height: bh,
      padding: EdgeInsets.all(bw * 0.14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.all(Radius.elliptical(bw / 2, bh * 0.55)),
        border: glow ? Border.all(color: AppColors.yellow, width: 5) : null,
        boxShadow: [
          BoxShadow(
            color: glow ? AppColors.yellow : Colors.black26,
            blurRadius: glow ? 16 : 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipOval(
        child: ColoredBox(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: WordImage(
              topic: widget.topic,
              word: word,
              resolver: widget.resolver,
            ),
          ),
        ),
      ),
    );
    if (glow) {
      body = KeyedSubtree(
        key: ValueKey('glow_${word.id}'),
        child: body
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .scale(
              begin: const Offset(1, 1),
              end: const Offset(1.1, 1.1),
              duration: 500.ms,
            ),
      );
    }
    return GestureDetector(
      key: ValueKey('choice_${word.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => pick(word),
      child: Opacity(
        opacity: other ? 0.35 : 1,
        child: ShakeBox(
          tick: lastWrongId == word.id ? wrongTick : 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              body,
              Container(
                width: 2,
                height: th - bh,
                color: Theme.of(context).colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
