import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/data/photo_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory support;
  late PhotoStore store;
  late File secret;
  final bytes = Uint8List.fromList([9, 8, 7]);

  setUp(() async {
    support = await Directory.systemTemp.createTemp('photo_store_edge_');
    store = PhotoStore(() async => support);
    secret = File(p.join(support.path, 'secret.txt'))..writeAsStringSync('s');
    await Directory(p.join(support.path, 'items_evil')).create();
    File(p.join(support.path, 'items_evil', 'f.jpg')).writeAsStringSync('e');
  });
  tearDown(() => support.delete(recursive: true));

  final rejected = throwsA(isA<PhotoStoreException>());

  bool evilIntact() =>
      File(p.join(support.path, 'items_evil', 'f.jpg')).existsSync();

  group('itemId độc hại', () {
    for (final id in [
      '..',
      '.',
      '../',
      '../items_evil', // thư mục anh em có tiền tố trùng "items"
      '../../secret.txt',
      'a/../..',
      'a/../../items_evil',
      r'..\items_evil',
      r'a\..\..\items_evil',
      '',
    ]) {
      test(
        'deleteItemDir("$id") bị từ chối hoặc không động tới ngoài items/',
        () async {
          await store.save(itemId: 'ok', photoId: '1', bytes: bytes);
          Object? error;
          try {
            await store.deleteItemDir(id);
          } on PhotoStoreException catch (e) {
            error = e;
          }
          expect(secret.existsSync(), isTrue);
          expect(evilIntact(), isTrue);
          // Thư mục gốc items/ và hồ sơ khác phải còn nguyên.
          expect(
            File(p.join(support.path, 'items', 'ok', '1.jpg')).existsSync(),
            isTrue,
            reason: 'không được xoá nhầm hồ sơ khác (lỗi: $error)',
          );
        },
      );

      test('save(itemId: "$id") không ghi ra ngoài items/', () async {
        try {
          await store.save(itemId: id, photoId: 'x', bytes: bytes);
        } on PhotoStoreException {
          // đúng kỳ vọng
        }
        expect(File(p.join(support.path, 'x.jpg')).existsSync(), isFalse);
        expect(
          File(p.join(support.path, 'items_evil', 'x.jpg')).existsSync(),
          isFalse,
        );
      });
    }

    test('itemId có dấu "/" lồng bên trong items/ vẫn nằm trong gốc', () async {
      final name = await store.save(itemId: 'a/b', photoId: 'x', bytes: bytes);
      expect(
        File(p.join(support.path, 'items', 'a', 'b', name)).existsSync(),
        isTrue,
      );
      await store.deleteItemDir('a/b');
      expect(
        Directory(p.join(support.path, 'items', 'a')).existsSync(),
        isTrue,
      );
      expect(
        Directory(p.join(support.path, 'items', 'a', 'b')).existsSync(),
        isFalse,
      );
    });
  });

  group('photoId / tên file lạ', () {
    test('photoId chứa ".." thoát lên → từ chối và không tạo file', () async {
      await expectLater(
        store.save(itemId: 'a', photoId: '../../evil', bytes: bytes),
        rejected,
      );
      expect(File(p.join(support.path, 'evil.jpg')).existsSync(), isFalse);
    });

    test('photoId rỗng tạo file ".jpg" nằm trong thư mục hồ sơ', () async {
      final name = await store.save(itemId: 'a', photoId: '', bytes: bytes);
      expect(name, '.jpg');
      expect(
        File(p.join(support.path, 'items', 'a', '.jpg')).existsSync(),
        isTrue,
      );
    });

    test('photoId tiếng Việt, khoảng trắng, emoji ghi/đọc lại được', () async {
      for (final id in ['ảnh đầu tiên', 'cây-trầu bà', 'x 😀']) {
        final name = await store.save(itemId: 'vn', photoId: id, bytes: bytes);
        expect(await (await store.fileFor('vn', name)).readAsBytes(), bytes);
      }
    });

    test('ghi đè cùng photoId thay nội dung, không nhân đôi file', () async {
      await store.save(itemId: 'a', photoId: 'p', bytes: bytes);
      await store.save(
        itemId: 'a',
        photoId: 'p',
        bytes: Uint8List.fromList([1]),
      );
      final dir = Directory(p.join(support.path, 'items', 'a'));
      expect(dir.listSync(), hasLength(1));
      expect(await File(p.join(dir.path, 'p.jpg')).readAsBytes(), [1]);
    });

    test('ảnh rỗng (0 byte) ghi được', () async {
      final name = await store.save(
        itemId: 'a',
        photoId: 'z',
        bytes: Uint8List(0),
      );
      expect((await store.fileFor('a', name)).lengthSync(), 0);
    });

    for (final name in [
      '..',
      '../secret.txt',
      '../../secret.txt',
      r'..\..\secret.txt',
      '../items_evil/f.jpg',
    ]) {
      test('deletePhoto(fileName: "$name") không xoá file ngoài', () async {
        try {
          await store.deletePhoto('a', name);
        } on PhotoStoreException {
          // đúng kỳ vọng
        }
        expect(secret.existsSync(), isTrue);
        expect(evilIntact(), isTrue);
      });

      if (const {
        '..',
        '../../secret.txt',
        r'..\..\secret.txt',
      }.contains(name)) {
        test(
          'fileFor(fileName: "$name") bị từ chối nếu thoát khỏi items/',
          () async {
            await expectLater(store.fileFor('a', name), rejected);
          },
        );
      }
    }

    test('deletePhoto với tên file rỗng không xoá thư mục hồ sơ', () async {
      await store.save(itemId: 'a', photoId: '1', bytes: bytes);
      await store.deletePhoto('a', '');
      expect(
        File(p.join(support.path, 'items', 'a', '1.jpg')).existsSync(),
        isTrue,
      );
    });

    test(
      'deletePhoto nhắm vào thư mục (không phải file) không xoá thư mục',
      () async {
        await store.save(itemId: 'a/sub', photoId: '1', bytes: bytes);
        await store.deletePhoto('a', 'sub');
        expect(
          File(p.join(support.path, 'items', 'a', 'sub', '1.jpg')).existsSync(),
          isTrue,
        );
      },
    );
  });

  group('thư mục / file không tồn tại hoặc bất thường', () {
    test('thư mục items/ chưa tồn tại: xoá không lỗi', () async {
      await store.deletePhoto('a', 'x.jpg');
      await store.deleteItemDir('a');
      expect(Directory(p.join(support.path, 'items')).existsSync(), isFalse);
    });

    test(
      'itemId trỏ tới một file thường: deleteItemDir bỏ qua, file giữ nguyên',
      () async {
        final f = File(p.join(support.path, 'items', 'filenotdir'))
          ..createSync(recursive: true);
        await store.deleteItemDir('filenotdir');
        expect(f.existsSync(), isTrue);
      },
    );

    test('xoá hai lần liên tiếp (idempotent)', () async {
      await store.save(itemId: 'a', photoId: '1', bytes: bytes);
      await store.deletePhoto('a', '1.jpg');
      await store.deletePhoto('a', '1.jpg');
      await store.deleteItemDir('a');
      await store.deleteItemDir('a');
    });

    test(
      'supportDir đổi giữa các lần gọi được đọc lại (không cache sai gốc)',
      () async {
        final other = await Directory.systemTemp.createTemp(
          'photo_store_other_',
        );
        addTearDown(() => other.delete(recursive: true));
        var current = support;
        final s = PhotoStore(() async => current);
        await s.save(itemId: 'a', photoId: '1', bytes: bytes);
        current = other;
        await s.save(itemId: 'a', photoId: '1', bytes: bytes);
        expect(
          File(p.join(other.path, 'items', 'a', '1.jpg')).existsSync(),
          isTrue,
        );
      },
    );

    test('lỗi lấy thư mục app lan ra nguyên vẹn (không nuốt)', () async {
      final s = PhotoStore(
        () async => throw const FileSystemException('không có bộ nhớ'),
      );
      await expectLater(
        s.save(itemId: 'a', photoId: '1', bytes: bytes),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}
