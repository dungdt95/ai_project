import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/storage/app_dirs.dart';

void main() {
  const dir = '/storage/emulated/0/Android/data/app/files/MusicPlayer';

  group('isAppOwnedFile', () {
    test('file trong thư mục app', () {
      expect(isAppOwnedFile('$dir/a.m4a', dir), isTrue);
      expect(isAppOwnedFile('$dir/imported/b.mp3', dir), isTrue);
    });

    test('file ngoài thư mục app', () {
      expect(isAppOwnedFile('/storage/emulated/0/Music/a.mp3', dir), isFalse);
    });

    test('thư mục anh em trùng tiền tố không tính', () {
      expect(isAppOwnedFile('${dir}X/a.mp3', dir), isFalse);
    });

    test('chính thư mục đó không tính là file bên trong', () {
      expect(isAppOwnedFile(dir, dir), isFalse);
    });

    test('đường dẫn có .. được chuẩn hoá', () {
      expect(isAppOwnedFile('$dir/../Music/a.mp3', dir), isFalse);
      expect(isAppOwnedFile('$dir/imported/../a.mp3', dir), isTrue);
    });
  });
}
