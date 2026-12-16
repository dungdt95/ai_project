import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../app/theme.dart';
import '../../../data/media_resolver.dart';
import '../../../domain/models/video_topic.dart';
import 'shake_box.dart';
import 'word_image.dart';

/// Thẻ ảnh vuông cho bé chạm/kéo. [glow] = gợi ý sáng đáp án đúng.
/// Key `glow_<wordId>` xuất hiện khi đang gợi ý (dùng cho test).
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.topic,
    required this.word,
    required this.resolver,
    required this.size,
    this.onTap,
    this.shakeTick = 0,
    this.glow = false,
    this.correct = false,
    this.dimmed = false,
  });

  final VideoTopic topic;
  final TopicWord word;
  final MediaResolver resolver;
  final double size;
  final VoidCallback? onTap;
  final int shakeTick;
  final bool glow;
  final bool correct;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final border = correct
        ? AppColors.correct
        : glow
        ? AppColors.yellow
        : Colors.transparent;
    Widget card = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.09),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.16),
        border: Border.all(color: border, width: 5),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      child: WordImage(topic: topic, word: word, resolver: resolver),
    );
    if (glow) {
      card = KeyedSubtree(
        key: ValueKey('glow_${word.id}'),
        child: card
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .scale(
              begin: const Offset(1, 1),
              end: const Offset(1.08, 1.08),
              duration: 500.ms,
            ),
      );
    } else if (correct) {
      card = card.animate().scale(
        begin: const Offset(1, 1),
        end: const Offset(1.12, 1.12),
        duration: 300.ms,
        curve: Curves.easeOutBack,
      );
    }
    return Semantics(
      button: true,
      label: 'Thẻ ảnh',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: dimmed ? 0.45 : 1,
          child: ShakeBox(tick: shakeTick, child: card),
        ),
      ),
    );
  }
}
