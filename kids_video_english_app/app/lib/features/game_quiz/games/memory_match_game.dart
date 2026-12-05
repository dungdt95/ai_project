import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../app/theme.dart';
import '../../../data/media_resolver.dart';
import '../../../domain/logic/quiz_generator.dart';
import '../../../domain/models/quiz_models.dart';
import '../../../services/audio_service.dart';
import '../../../domain/models/video_topic.dart';
import '../logic/memory_board.dart';
import '../widgets/word_image.dart';

/// Lật Thẻ Nhớ: 6 thẻ (3 cặp ảnh giống nhau); đếm số lần lật sai.
class MemoryMatchGame extends StatefulWidget {
  const MemoryMatchGame({
    super.key,
    required this.round,
    required this.topic,
    required this.resolver,
    required this.audio,
    required this.onDone,
    this.random,
  });

  final QuizRound round;
  final VideoTopic topic;
  final MediaResolver resolver;
  final AudioService audio;
  final ValueChanged<RoundOutcome> onDone;
  final Random? random;

  @override
  State<MemoryMatchGame> createState() => _MemoryMatchGameState();
}

class _MemoryMatchGameState extends State<MemoryMatchGame> {
  static const _flipBackDelay = Duration(milliseconds: 900);
  static const _doneDelay = Duration(milliseconds: 1100);

  late final MemoryBoard _board;
  bool _locked = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _board = MemoryBoard(widget.round.pairs, widget.random ?? Random());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.audio.playInstruction('memory_intro'));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tap(int i) {
    if (_locked) return;
    final card = _board.cards[i];
    final result = _board.flip(i);
    if (result == FlipResult.ignored) return;
    setState(() {});
    unawaited(
      widget.audio.speakWord(
        card.word,
        widget.resolver.wordAudio(widget.topic, card.word),
      ),
    );
    switch (result) {
      case FlipResult.match:
        unawaited(widget.audio.playSfx('tap_pop'));
        if (_board.complete) {
          _locked = true;
          unawaited(widget.audio.praise());
          final outcome = RoundOutcome(
            firstTry: QuizGenerator.memoryFirstTry(_board.wrong),
          );
          _timer = Timer(_doneDelay, () {
            if (mounted) widget.onDone(outcome);
          });
        }
      case FlipResult.mismatch:
        _locked = true;
        unawaited(widget.audio.tryAgain());
        _timer = Timer(_flipBackDelay, () {
          if (!mounted) return;
          setState(() {
            _board.hideMismatch();
            _locked = false;
          });
        });
      case FlipResult.first || FlipResult.ignored:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hintWord = _board.wrong >= 2 && !_board.complete
        ? _board.lastMismatchWordId
        : null;
    return LayoutBuilder(
      builder: (context, box) {
        final size = min(
          min((box.maxWidth - 32 - 24) / 3, 130.0),
          (box.maxHeight - 70) / 2 - 12,
        ).clamp(64.0, 130.0);
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Find the pairs!',
                key: const Key('game_prompt'),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (var row = 0; row < 2; row++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var col = 0; col < 3; col++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: _card(row * 3 + col, size, hintWord),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _card(int i, double size, String? hintWord) {
    if (i >= _board.cards.length) return SizedBox(width: size, height: size);
    final data = _board.cards[i];
    final up = _board.isFaceUp(i);
    final matched = _board.matched.contains(i);
    final glow = !up && hintWord == data.word.id;
    final scheme = Theme.of(context).colorScheme;
    Widget face = AnimatedContainer(
      key: ValueKey(up),
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      padding: EdgeInsets.all(up ? size * 0.09 : 0),
      decoration: BoxDecoration(
        color: up ? Colors.white : AppColors.orange,
        borderRadius: BorderRadius.circular(size * 0.16),
        border: Border.all(
          color: matched
              ? AppColors.correct
              : glow
              ? AppColors.yellow
              : scheme.outline,
          width: matched || glow ? 5 : 2,
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 3)),
        ],
      ),
      child: up
          ? WordImage(
              topic: widget.topic,
              word: data.word,
              resolver: widget.resolver,
            )
          : Icon(
              Icons.question_mark_rounded,
              size: size * 0.5,
              color: Colors.white,
            ),
    );
    if (glow) {
      face = KeyedSubtree(
        key: ValueKey('glow_${data.id}'),
        child: face
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .scale(
              begin: const Offset(1, 1),
              end: const Offset(1.08, 1.08),
              duration: 500.ms,
            ),
      );
    }
    return GestureDetector(
      key: ValueKey('memory_card_${data.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _tap(i),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: face,
      ),
    );
  }
}
