import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/library/domain/scan_logic.dart';
import 'package:music_player/features/library/domain/song.dart';

Song _song(String id, String path) => Song(
      id: id,
      title: 't$id',
      artist: 'a',
      album: 'al',
      filePath: path,
      durationMs: 1000,
      addedAt: DateTime(2026),
    );

// Chuẩn hoá theo nền tảng đang chạy test (Windows đổi '/' thành '\').
String n(String path) => normalizeSongPath(path);

void main() {
  group('selectMissingSongs', () {
    test('chọn đúng bài không còn file', () {
      final songs = [
        _song('1', '/m/a.mp3'),
        _song('2', '/m/b.mp3'),
        _song('3', '/m/c.mp3')
      ];
      final missing = selectMissingSongs(songs, {n('/m/a.mp3'), n('/m/c.mp3')});
      expect(missing.map((s) => s.id), ['2']);
    });

    test('so khớp sau khi chuẩn hoá đường dẫn', () {
      final songs = [_song('1', '/m/x/../a.mp3')];
      expect(selectMissingSongs(songs, {n('/m/a.mp3')}), isEmpty);
    });

    test('thư viện rỗng hoặc đủ file thì không có bài mất', () {
      expect(selectMissingSongs([], {n('/m/a.mp3')}), isEmpty);
      expect(selectMissingSongs([_song('1', '/m/a.mp3')], {n('/m/a.mp3')}),
          isEmpty);
    });
  });

  group('isAlreadyInLibrary', () {
    test('trùng id', () {
      expect(
          isAlreadyInLibrary(
              id: '1', path: '/new/p.mp3', knownIds: {'1'}, knownPaths: {}),
          isTrue);
    });

    test('trùng đường dẫn dù id khác (bài đã chuyển ra Music)', () {
      expect(
          isAlreadyInLibrary(
              id: '99',
              path: '/m/./a.mp3',
              knownIds: {'1'},
              knownPaths: {n('/m/a.mp3')}),
          isTrue);
    });

    test('bài mới hoàn toàn', () {
      expect(
          isAlreadyInLibrary(
              id: '2',
              path: '/m/b.mp3',
              knownIds: {'1'},
              knownPaths: {n('/m/a.mp3')}),
          isFalse);
    });
  });

  group('isSupportedAudioFile', () {
    test('nhận diện đúng định dạng audio hỗ trợ (không phân biệt hoa thường)',
        () {
      for (final ext in kSupportedAudioExtensions) {
        expect(isSupportedAudioFile('/music/song$ext'), isTrue);
        expect(isSupportedAudioFile('/music/song${ext.toUpperCase()}'), isTrue);
      }
      expect(isSupportedAudioFile('/music/cover.jpg'), isFalse);
      expect(isSupportedAudioFile('/music/notes.txt'), isFalse);
      expect(isSupportedAudioFile('/music/noext'), isFalse);
    });
  });

  group('parseSongTitleArtistFromFileName', () {
    test('tách được Nghệ sĩ - Tên bài hát từ đường dẫn có đuôi', () {
      final parsed = parseSongTitleArtistFromFileName(
        r'C:\Music\Sơn Tùng M-TP - Lạc Trôi (Live).mp3',
      );
      expect(parsed.artist, 'Sơn Tùng M-TP');
      expect(parsed.title, 'Lạc Trôi (Live)');
    });

    test('giữ nhiều dấu gạch ngang trong tên bài hát', () {
      final parsed = parseSongTitleArtistFromFileName(
        'Artist - Part 1 - Part 2.flac',
      );
      expect(parsed.artist, 'Artist');
      expect(parsed.title, 'Part 1 - Part 2');
    });

    test('không có dấu gạch ngang thì artist là Unknown', () {
      final parsed = parseSongTitleArtistFromFileName('Dr. Dre Still.mp3');
      expect(parsed.artist, 'Unknown');
      expect(parsed.title, 'Dr. Dre Still');
    });

    test('tên rỗng vẫn trả fallback an toàn', () {
      final parsed = parseSongTitleArtistFromFileName('   ');
      expect(parsed.artist, 'Unknown');
      expect(parsed.title, 'Unknown');
    });
  });
}
