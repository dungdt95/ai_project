import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/audio/player_provider.dart';
import 'package:music_player/features/library/domain/song.dart';

void main() {
  group('withoutSongId', () {
    test('gỡ mọi lần xuất hiện, giữ thứ tự còn lại', () {
      expect(withoutSongId(['a', 'b', 'a', 'c'], 'a'), ['b', 'c']);
    });

    test('id không có thì danh sách giữ nguyên', () {
      expect(withoutSongId(['a', 'b'], 'z'), ['a', 'b']);
    });
  });

  group('PlayerState.copyWith', () {
    test('clearCurrentSong đặt currentSong về null', () {
      final song = Song(
        id: '1',
        title: 't',
        artist: 'a',
        album: 'b',
        filePath: '/x/1.mp3',
        durationMs: 1,
        addedAt: DateTime(2026),
      );
      final s = PlayerState(currentSong: song);
      expect(s.copyWith().currentSong, song);
      expect(s.copyWith(clearCurrentSong: true).currentSong, isNull);
    });
  });
}
