import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/library/domain/song.dart';
import 'package:music_player/features/library/domain/song_groups.dart';

Song s(String id,
        {String artist = 'x', String album = 'y', String? art, String? title}) =>
    Song(
      id: id,
      title: title ?? id,
      artist: artist,
      album: album,
      filePath: '/$id.mp3',
      durationMs: 1000,
      addedAt: DateTime(2020),
      artworkPath: art,
    );

void main() {
  test('gom nghệ sĩ bỏ qua hoa/thường và dấu, tên hiển thị là biến thể phổ biến nhất', () {
    final g = groupByArtist([
      s('1', artist: 'Sơn Tùng'),
      s('2', artist: 'son tung'),
      s('3', artist: 'Sơn Tùng'),
      s('4', artist: 'Đen'),
    ]);
    expect(g.length, 2);
    expect(g[0].name, 'Đen');
    expect(g[1].name, 'Sơn Tùng');
    expect(g[1].songs.map((x) => x.id), ['1', '2', '3']);
  });

  test('Unknown xếp cuối, tên rỗng tính là Unknown', () {
    final g = groupByArtist([
      s('1', artist: 'Unknown'),
      s('2', artist: 'Zed'),
      s('3', artist: ''),
      s('4', artist: 'Abe'),
    ]);
    expect(g.map((x) => x.name), ['Abe', 'Zed', 'Unknown']);
    expect(g.last.songs.length, 2);
  });

  test('gom album: Unknown Album xếp cuối', () {
    final g = groupByAlbum([
      s('1', album: 'Unknown Album'),
      s('2', album: 'Beta'),
      s('3', album: 'Alpha'),
    ]);
    expect(g.map((x) => x.name), ['Alpha', 'Beta', 'Unknown Album']);
  });

  test('ảnh bìa lấy của bài đầu tiên có ảnh', () {
    final g = groupByAlbum([
      s('1', album: 'A'),
      s('2', album: 'A', art: '/b.jpg'),
      s('3', album: 'A', art: '/c.jpg'),
    ]);
    expect(g.single.artworkPath, '/b.jpg');
    expect(groupByAlbum([s('1')]).single.artworkPath, isNull);
  });

  test('filterSongs khớp title/artist/album không dấu và dùng cache', () {
    final songs = [
      s('1', title: 'Lạc Trôi', artist: 'Sơn Tùng M-TP'),
      s('2', title: 'Hai', artist: 'Đen', album: 'Ngày Xưa'),
    ];
    final cache = <String, String>{};
    expect(filterSongs(songs, 'son tung', cache).map((x) => x.id), ['1']);
    expect(filterSongs(songs, 'DEN', cache).map((x) => x.id), ['2']);
    expect(filterSongs(songs, 'ngay xua', cache).map((x) => x.id), ['2']);
    expect(filterSongs(songs, '  ', cache).length, 2);
    expect(cache.length, 2);
  });

  test('filterGroups lọc theo tên nhóm', () {
    final g = groupByArtist([s('1', artist: 'Sơn Tùng'), s('2', artist: 'Đen')]);
    expect(filterGroups(g, 'den').map((x) => x.name), ['Đen']);
  });
}
