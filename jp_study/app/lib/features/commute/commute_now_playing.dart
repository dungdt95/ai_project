import 'package:flutter/material.dart';

import '../../data/commute/commute_models.dart';
import '../../data/commute/commute_player.dart';

/// Thẻ "Đang phát": mục hiện tại + Tạm dừng/Tiếp tục, Mục kế, Dừng.
class CommuteNowPlaying extends StatelessWidget {
  const CommuteNowPlaying({super.key, required this.state, required this.player});

  final CommuteState state;
  final CommutePlayer player;

  @override
  Widget build(BuildContext context) {
    final entry = state.entry;
    final text = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey('commute_now_playing'),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Mục ${state.index + 1}/${state.total}', style: text.labelMedium),
            const SizedBox(height: 4),
            Text(entry?.title ?? '', style: text.headlineSmall, key: const ValueKey('commute_title')),
            if (entry != null && entry.meaning.isNotEmpty) Text(entry.meaning, key: const ValueKey('commute_meaning')),
            if (state.ttsUnavailable)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Máy chưa có giọng đọc tiếng Việt: chỉ phát âm thanh, nghĩa hiện bằng chữ.',
                  style: text.bodySmall,
                  key: const ValueKey('commute_tts_note'),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton.filled(
                  key: const ValueKey('commute_toggle'),
                  tooltip: state.isPlaying ? 'Tạm dừng' : 'Tiếp tục',
                  iconSize: 32,
                  onPressed: () => state.isPlaying ? player.pause() : player.resume(),
                  icon: Icon(state.isPlaying ? Icons.pause : Icons.play_arrow),
                ),
                IconButton.outlined(
                  key: const ValueKey('commute_next'),
                  tooltip: 'Mục kế tiếp',
                  iconSize: 32,
                  onPressed: player.next,
                  icon: const Icon(Icons.skip_next),
                ),
                IconButton.outlined(
                  key: const ValueKey('commute_stop'),
                  tooltip: 'Dừng',
                  iconSize: 32,
                  onPressed: player.stop,
                  icon: const Icon(Icons.stop),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
