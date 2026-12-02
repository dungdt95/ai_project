import 'dart:async';

import 'package:be_vui_tieng_anh/app/providers.dart';
import 'package:be_vui_tieng_anh/core/media.dart';
import 'package:be_vui_tieng_anh/data/languages.dart';
import 'package:be_vui_tieng_anh/data/models.dart';
import 'package:be_vui_tieng_anh/features/songs/song_karaoke_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

/// Âm thanh giả: điều khiển vị trí phát bằng tay để chạy karaoke trong test.
class PositionAudio extends Fake implements AudioService {
  final pos = StreamController<Duration>.broadcast();
  final state = StreamController<PlayerState>.broadcast();
  @override
  Stream<Duration> get positionStream => pos.stream;
  @override
  Stream<PlayerState> get playerStateStream => state.stream;
  @override
  Future<void> play(String? path, String fallbackText, {String? baseDir}) async {}
  @override
  Future<void> stop() async {}
}

const lines = [
  'Head and tummy, arms and legs!', // ~30 ký tự: độ dài câu hát thường gặp
  'Eyes and ears and mouth and nose!',
  'Clap your hands and stamp your feet!',
  'Wave hello to everyone you meet!',
  'Jump up high and touch the sky!',
  'Wiggle your fingers, say goodbye!',
  'Head and tummy, arms and legs, arms and legs!', // câu dài nhất
  'Now we sing it one more time!',
];

final song = Song(
  id: 's',
  title: 'My Wonderful Body Song For Little Friends',
  audio: '',
  cover: '',
  lyrics: [for (var i = 0; i < lines.length; i++) LyricLine(2.0 + i * 3, lines[i])],
);

void main() {
  for (final size in const [Size(568, 320), Size(640, 360), Size(1280, 800)]) {
    testWidgets('Karaoke ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final audio = PositionAudio();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          audioProvider.overrideWithValue(audio),
          activeLanguageConfigProvider.overrideWithValue(kEnglish),
        ],
        child: MaterialApp(home: SongKaraokeScreen(song: song, baseDir: null)),
      ));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: 'không được tràn khung');

      // Tên bài: một dòng.
      final title = tester.renderObject<RenderParagraph>(find.text(song.title).first);
      expect(title.size.height < title.text.style!.fontSize! * 2, isTrue, reason: 'tên bài bị xuống dòng');

      // Nút Replay nằm trong màn hình.
      final replay = tester.getRect(find.text(kEnglish.prompts.replayButton));
      expect(replay.bottom <= size.height && replay.right <= size.width, isTrue, reason: 'nút Replay bị che: $replay');

      // (Không kiểm tra số dòng của lời hát: font test vẽ mỗi ký tự rộng ~1em, khác font thật.)

      // Hát tới câu 7: câu đó được cuộn vào khung lời.
      audio.pos.add(const Duration(seconds: 20, milliseconds: 100));
      await tester.pump(); // nhận vị trí mới → dựng lại
      await tester.pump(); // khung kế: bắt đầu cuộn tới câu đang hát
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(tester.takeException(), isNull);
      final viewport = tester.getRect(find.byKey(const Key('karaoke_lyrics')));
      final current = tester.getRect(find.text(lines[6]));
      expect(current.top >= viewport.top - 1 && current.bottom <= viewport.bottom + 1, isTrue,
          reason: 'câu đang hát nằm ngoài khung lời: $current / $viewport');

      await tester.pumpWidget(const SizedBox());
      await audio.pos.close();
      await audio.state.close();
    });
  }
}
