import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quanlynhatro/services/backup_service.dart';
import 'package:quanlynhatro/services/media_store.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('qlnt_media_'));
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  });

  ArchiveFile entry(String name, List<int> data) =>
      ArchiveFile(name, data.length, data);

  test('addMediaToArchive: đưa file media/ vào zip với đường dẫn tương đối',
      () async {
    final store = MediaStore(root: dir);
    final rel = await store.saveImage(
        Uint8List.fromList([1, 2, 3]), 'meters/2026_12',
        fileName: 'r1_elec.jpg');
    expect(rel, 'media/meters/2026_12/r1_elec.jpg');

    final archive = Archive();
    expect(await BackupService.addMediaToArchive(archive, dir), 1);
    expect(archive.single.name, rel);
    expect(archive.single.content, [1, 2, 3]);
  });

  test('không có thư mục media -> 0 file', () async {
    expect(await BackupService.addMediaToArchive(Archive(), dir), 0);
  });

  test('extractMediaEntries giữ cấu trúc, ảnh đọc lại được qua MediaStore',
      () async {
    final archive = Archive()
      ..addFile(entry('media/meters/2026_12/a.jpg', [9, 8, 7]))
      ..addFile(entry('media/pending/b.jpg', [5]));
    final target = Directory(p.join(dir.path, 'may2'))..createSync();
    expect(await BackupService.extractMediaEntries(archive, target), 2);

    final f = await MediaStore(root: target).resolve('media/meters/2026_12/a.jpg');
    expect(f.readAsBytesSync(), [9, 8, 7]);
  });

  test('chặn path traversal và đường dẫn tuyệt đối khi giải nén', () async {
    final target = Directory(p.join(dir.path, 'docs'))..createSync();
    final archive = Archive()
      ..addFile(entry('media/../evil.txt', [1]))
      ..addFile(entry('media/a/../../evil2.txt', [1]))
      ..addFile(entry('../evil3.txt', [1]))
      ..addFile(entry('/abs/evil4.txt', [1]))
      ..addFile(entry('C:/evil5.txt', [1]))
      ..addFile(entry(r'media\..\evil6.txt', [1]))
      ..addFile(entry('khac/x.jpg', [1]))
      ..addFile(entry('media/ok.jpg', [1]));
    expect(await BackupService.extractMediaEntries(archive, target), 1);
    expect(File(p.join(target.path, 'media', 'ok.jpg')).existsSync(), isTrue);
    expect(File(p.join(dir.path, 'evil.txt')).existsSync(), isFalse);
    expect(File(p.join(dir.path, 'evil2.txt')).existsSync(), isFalse);
    expect(File(p.join(dir.path, 'evil3.txt')).existsSync(), isFalse);
    expect(File(p.join(target.path, 'evil2.txt')).existsSync(), isFalse);
  });

  test('MediaStore: resolve từ chối đường dẫn thoát khỏi media/', () async {
    final store = MediaStore(root: dir);
    expect(() => store.resolve('media/../x.jpg'), throwsArgumentError);
    expect(() => store.resolve('/etc/passwd'), throwsArgumentError);
    expect(() => store.resolve('other/x.jpg'), throwsArgumentError);
    expect(() => store.saveImage(Uint8List(1), '../x'), throwsArgumentError);
  });
}
