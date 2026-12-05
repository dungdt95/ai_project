import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/library/domain/auto_playlists.dart';
import 'package:music_player/features/library/domain/song.dart';

Song song(String id,
        {bool fav = false, int plays = 0, DateTime? last}) =>
    Song(
      id: id,
      title: id,
      artist: 'x',
      album: 'y',
      filePath: '/$id.mp3',
      durationMs: 1000,
      addedAt: DateTime(2020),
      isFavorite: fav,
      playCount: plays,
      lastPlayedAt: last,
    );

void main() {
  test('Yêu thích chỉ gồm bài đã thích, giữ thứ tự thư viện', () {
    final r = selectAutoPlaylist(AutoPlaylistKind.favorites,
        [song('a', fav: true), song('b'), song('c', fav: true)]);
    expect(r.map((s) => s.id), ['a', 'c']);
  });

  test('Nghe gần đây: mới nhất trước, bỏ bài chưa nghe, tối đa limit', () {
    final songs = [
      song('a', last: DateTime(2024, 1, 1)),
      song('b'),
      song('c', last: DateTime(2024, 3, 1)),
      song('d', last: DateTime(2024, 2, 1)),
    ];
    expect(selectAutoPlaylist(AutoPlaylistKind.recent, songs).map((s) => s.id),
        ['c', 'd', 'a']);
    expect(selectAutoPlaylist(AutoPlaylistKind.recent, songs, limit: 2).map((s) => s.id),
        ['c', 'd']);
  });

  test('Nghe nhiều nhất: playCount > 0, giảm dần, hòa thì nghe gần hơn trước', () {
    final songs = [
      song('a', plays: 2, last: DateTime(2024, 1, 1)),
      song('b'),
      song('c', plays: 5),
      song('d', plays: 2, last: DateTime(2024, 5, 1)),
    ];
    expect(selectAutoPlaylist(AutoPlaylistKind.mostPlayed, songs).map((s) => s.id),
        ['c', 'd', 'a']);
  });

  test('giới hạn mặc định 50 bài', () {
    final songs = [for (var i = 0; i < 80; i++) song('s$i', plays: i + 1)];
    expect(selectAutoPlaylist(AutoPlaylistKind.mostPlayed, songs).length, 50);
  });

  test('không sửa danh sách đầu vào', () {
    final songs = [song('a', plays: 1), song('b', plays: 9)];
    selectAutoPlaylist(AutoPlaylistKind.mostPlayed, songs);
    expect(songs.map((s) => s.id), ['a', 'b']);
  });
}
