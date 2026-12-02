import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m13_providers.dart';
import '../../data/chat/japanese_speech.dart';

/// Nút loa đọc phần tiếng Nhật của tin nhắn bot. Ẩn khi máy không có giọng `ja-JP` hoặc tin không có tiếng Nhật.
/// Bấm lại khi đang đọc → dừng.
class SpeakButton extends ConsumerWidget {
  const SpeakButton({super.key, required this.id, required this.text});

  final int id;
  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final available = ref.watch(japaneseTtsAvailableProvider).asData?.value ?? false;
    if (!available || japaneseSpeechText(text).isEmpty) return const SizedBox.shrink();
    final speaking = ref.watch(chatSpeechProvider) == id;
    return IconButton(
      key: ValueKey('speak_$id'),
      visualDensity: VisualDensity.compact,
      tooltip: speaking ? 'Dừng đọc' : 'Đọc to tiếng Nhật',
      icon: Icon(speaking ? Icons.stop_circle_outlined : Icons.volume_up_outlined, size: 18),
      onPressed: () => ref.read(chatSpeechProvider.notifier).toggle(id, text),
    );
  }
}
