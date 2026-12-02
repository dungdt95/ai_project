import 'dart:io';

import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

void main() {
  test('đường dẫn an toàn', () {
    for (final ok in ['manifest.json', 'data/vocab.json', 'media/audio/a_1.mp3', 'media/', 'a/b/']) {
      expect(isSafeEntryPath(ok), isTrue, reason: ok);
    }
  });

  test('zip-slip và đường dẫn nguy hiểm bị từ chối', () {
    for (final bad in [
      '',
      '../evil.txt',
      'a/../../evil.txt',
      'a/..',
      '/etc/passwd',
      r'\windows\x',
      r'a\..\b',
      'C:/Windows/x',
      'c:evil',
      'a//b',
      './a',
      'a/./b',
      '/',
      'a\u0000b',
    ]) {
      expect(isSafeEntryPath(bad), isFalse, reason: bad);
    }
  });

  test('isSymlinkMode', () {
    expect(isSymlinkMode(0xA1FF), isTrue); // lrwxrwxrwx
    expect(isSymlinkMode(0x81A4), isFalse); // file thường 0644
    expect(isSymlinkMode(0x41ED), isFalse); // thư mục
  });

  group('DirectoryPackFileSystem', () {
    late Directory tmp;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('jpack_fs_');
      File('${tmp.path}/manifest.json').writeAsStringSync('\uFEFF{"a":1}');
      Directory('${tmp.path}/data').createSync();
      File('${tmp.path}/data/x.json').writeAsStringSync('[]');
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    test('đọc file, bỏ BOM, exists', () {
      final fs = DirectoryPackFileSystem(tmp.path);
      expect(fs.exists('data/x.json'), isTrue);
      expect(fs.exists('data/none.json'), isFalse);
      expect(fs.readString('manifest.json'), '{"a":1}');
    });

    test('từ chối thoát khỏi thư mục gốc', () {
      final fs = DirectoryPackFileSystem('${tmp.path}/data');
      expect(fs.exists('../manifest.json'), isFalse);
      expect(() => fs.readString('../manifest.json'), throwsStateError);
    });
  });
}
