import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/library/domain/export_naming.dart';

void main() {
  group('exportDisplayName', () {
    test('ghép "artist - title" kèm đuôi file gốc', () {
      expect(
        exportDisplayName(artist: 'Sơn Tùng', title: 'Hãy trao cho anh', filePath: '/a/b.m4a'),
        'Sơn Tùng - Hãy trao cho anh.m4a',
      );
    });

    test('bỏ ký tự cấm và gộp khoảng trắng', () {
      expect(
        exportDisplayName(artist: 'A/B', title: 'What?: "Is" <this>|*', filePath: 'x.mp3'),
        'A B - What Is this.mp3',
      );
    });

    test('nghệ sĩ Unknown/trống chỉ dùng tên bài', () {
      expect(exportDisplayName(artist: 'Unknown', title: 'T', filePath: 'x.m4a'), 'T.m4a');
      expect(exportDisplayName(artist: ' ', title: 'T', filePath: 'x.m4a'), 'T.m4a');
    });

    test('tên bài rỗng dùng tên file; không có gì thì dùng tên mặc định', () {
      expect(exportDisplayName(artist: '', title: '', filePath: '/a/song one.m4a'), 'song one.m4a');
      expect(exportDisplayName(artist: '', title: '???', filePath: ''), 'Bai hat.m4a');
    });

    test('cắt tên quá dài và không kết thúc bằng dấu chấm', () {
      final name = exportDisplayName(artist: '', title: 'a' * 300, filePath: 'x.m4a');
      expect(name.length, 120 + '.m4a'.length);
      expect(exportDisplayName(artist: '', title: 'Hi...', filePath: 'x.m4a'), 'Hi.m4a');
    });
  });

  test('audioMimeType theo đuôi', () {
    expect(audioMimeType('/a/b.M4A'), 'audio/mp4');
    expect(audioMimeType('/a/b.mp3'), 'audio/mpeg');
    expect(audioMimeType('/a/b.webm'), 'audio/webm');
    expect(audioMimeType('/a/b.xyz'), 'audio/mpeg');
  });
}
