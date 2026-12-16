import 'package:flutter/material.dart';

import '../../../data/media_resolver.dart';
import '../../../domain/models/video_topic.dart';

/// Ảnh của một từ; thiếu/lỗi ảnh thì hiện chữ của từ để game vẫn chơi được.
class WordImage extends StatelessWidget {
  const WordImage({
    super.key,
    required this.topic,
    required this.word,
    required this.resolver,
    this.fit = BoxFit.contain,
  });

  final VideoTopic topic;
  final TopicWord word;
  final MediaResolver resolver;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final provider = resolver.imageProvider(resolver.wordImage(topic, word));
    final fallback = Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            word.text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.black87,
            ),
          ),
        ),
      ),
    );
    if (provider == null) return fallback;
    return Image(
      image: provider,
      fit: fit,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
