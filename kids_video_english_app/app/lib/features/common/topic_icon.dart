import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/models/video_topic.dart';

/// Icon chủ đề; lỗi/thiếu ảnh thì hiện biểu tượng thay thế.
class TopicIcon extends ConsumerWidget {
  const TopicIcon({super.key, required this.topic, this.size});

  final VideoTopic topic;
  final double? size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolver = ref.watch(mediaResolverProvider);
    final provider = resolver.imageProvider(resolver.icon(topic));
    final fallback = Icon(
      Icons.menu_book_rounded,
      size: size ?? 48,
      color: Theme.of(context).colorScheme.primary,
    );
    if (provider == null) return fallback;
    return Image(
      image: provider,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
