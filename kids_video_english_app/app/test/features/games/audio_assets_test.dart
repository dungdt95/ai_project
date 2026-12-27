import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/services/audio_service.dart';

/// Q1: game chỉ được tham chiếu các tệp âm thanh thật sự có trong assets.
void main() {
  bool exists(String rel) => File(rel).existsSync();

  test('mọi instruction/sfx mà game dùng đều tồn tại', () {
    final names = <String>[
      'assets/audio/instructions/where_is.mp3',
      'assets/audio/instructions/memory_intro.mp3',
      'assets/audio/instructions/celebrate_sticker.mp3',
      'assets/audio/sfx/tap_pop.mp3',
      for (var i = 1; i <= JustAudioService.praiseCount; i++)
        'assets/audio/instructions/praise_$i.mp3',
      for (var i = 1; i <= JustAudioService.tryAgainCount; i++)
        'assets/audio/instructions/try_again_$i.mp3',
    ];
    final missing = names.where((n) => !exists(n)).toList();
    expect(missing, isEmpty);
  });
}
