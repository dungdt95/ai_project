import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/youtube/domain/youtube_link.dart';

void main() {
  test('watch?v= thuần', () {
    final l = parseYoutubeLink('https://www.youtube.com/watch?v=dQw4w9WgXcQ')!;
    expect(l.videoId, 'dQw4w9WgXcQ');
    expect(l.playlistId, isNull);
    expect(l.hasRealPlaylist, isFalse);
  });

  test('watch?v= kèm list thật', () {
    final l = parseYoutubeLink(
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLabc123&index=2')!;
    expect(l.videoId, 'dQw4w9WgXcQ');
    expect(l.playlistId, 'PLabc123');
    expect(l.hasRealPlaylist, isTrue);
  });

  test('mix RD không tính là playlist thật', () {
    final l = parseYoutubeLink(
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=RDdQw4w9WgXcQ')!;
    expect(l.isMix, isTrue);
    expect(l.hasRealPlaylist, isFalse);
  });

  test('youtu.be có list', () {
    final l =
        parseYoutubeLink('https://youtu.be/dQw4w9WgXcQ?list=PLxyz&si=abc')!;
    expect(l.videoId, 'dQw4w9WgXcQ');
    expect(l.playlistId, 'PLxyz');
  });

  test('chỉ có list=', () {
    final l = parseYoutubeLink('https://www.youtube.com/playlist?list=PLxyz')!;
    expect(l.videoId, isNull);
    expect(l.isPlaylistOnly, isTrue);
  });

  test('shorts, m.youtube.com, thiếu scheme', () {
    expect(parseYoutubeLink('youtube.com/shorts/dQw4w9WgXcQ')!.videoId,
        'dQw4w9WgXcQ');
    expect(parseYoutubeLink('m.youtube.com/watch?v=dQw4w9WgXcQ')!.videoId,
        'dQw4w9WgXcQ');
  });

  test('không phải link YouTube / thiếu id', () {
    expect(parseYoutubeLink('lofi hip hop'), isNull);
    expect(parseYoutubeLink('https://example.com/watch?v=dQw4w9WgXcQ'), isNull);
    expect(parseYoutubeLink('https://www.youtube.com/'), isNull);
    expect(parseYoutubeLink('https://www.youtube.com/watch?v=abc'), isNull);
  });
}
