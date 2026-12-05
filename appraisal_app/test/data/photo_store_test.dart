import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/data/photo_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory support;
  late PhotoStore store;

  setUp(() async {
    support = await Directory.systemTemp.createTemp('photo_store_');
    store = PhotoStore(() async => support);
  });
  tearDown(() => support.delete(recursive: true));

  final bytes = Uint8List.fromList([1, 2, 3, 4]);

  test('lưu ảnh vào items/<itemId>/<photoId>.jpg', () async {
    final name = await store.save(
      itemId: 'item1',
      photoId: 'ph1',
      bytes: bytes,
    );
    expect(name, 'ph1.jpg');
    final file = File(p.join(support.path, 'items', 'item1', 'ph1.jpg'));
    expect(await file.readAsBytes(), bytes);
    expect((await store.fileFor('item1', name)).path, file.path);
  });

  test('xoá một ảnh và xoá cả thư mục hồ sơ', () async {
    await store.save(itemId: 'a', photoId: '1', bytes: bytes);
    await store.save(itemId: 'a', photoId: '2', bytes: bytes);
    await store.deletePhoto('a', '1.jpg');
    expect(
      File(p.join(support.path, 'items', 'a', '1.jpg')).existsSync(),
      isFalse,
    );
    expect(
      File(p.join(support.path, 'items', 'a', '2.jpg')).existsSync(),
      isTrue,
    );
    await store.deleteItemDir('a');
    expect(Directory(p.join(support.path, 'items', 'a')).existsSync(), isFalse);
  });

  test('xoá thứ không tồn tại không lỗi', () async {
    await store.deletePhoto('khong', 'co.jpg');
    await store.deleteItemDir('khong');
  });

  group('từ chối đường dẫn ngoài thư mục app', () {
    late File outside;

    setUp(() async {
      outside = File(p.join(support.path, 'secret.txt'))
        ..writeAsStringSync('x');
      await Directory(p.join(support.path, 'other')).create();
    });

    test('deleteItemDir với ".." không xoá thư mục cha', () async {
      await expectLater(
        store.deleteItemDir('..'),
        throwsA(isA<PhotoStoreException>()),
      );
      expect(outside.existsSync(), isTrue);
      expect(Directory(p.join(support.path, 'other')).existsSync(), isTrue);
    });

    test('deleteItemDir với chuỗi rỗng không xoá cả thư mục items', () async {
      await store.save(itemId: 'a', photoId: '1', bytes: bytes);
      await expectLater(
        store.deleteItemDir(''),
        throwsA(isA<PhotoStoreException>()),
      );
      expect(
        Directory(p.join(support.path, 'items', 'a')).existsSync(),
        isTrue,
      );
    });

    test('deletePhoto với đường dẫn thoát lên ngoài', () async {
      await expectLater(
        store.deletePhoto('a', '../../secret.txt'),
        throwsA(isA<PhotoStoreException>()),
      );
      expect(outside.existsSync(), isTrue);
    });

    test('save với itemId thoát ra ngoài', () async {
      await expectLater(
        store.save(itemId: '../other', photoId: 'x', bytes: bytes),
        throwsA(isA<PhotoStoreException>()),
      );
      expect(
        File(p.join(support.path, 'other', 'x.jpg')).existsSync(),
        isFalse,
      );
    });

    test(
      'đường dẫn tuyệt đối làm itemId vẫn bị chặn hoặc nằm trong items',
      () async {
        final abs = p.join(support.path, 'other');
        // join trên Windows/POSIX với đường dẫn tuyệt đối có thể thay hẳn gốc.
        await expectLater(
          store.deleteItemDir(abs),
          throwsA(isA<PhotoStoreException>()),
        );
        expect(Directory(abs).existsSync(), isTrue);
      },
    );
  });
}
