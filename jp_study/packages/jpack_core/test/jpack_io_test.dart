import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:jpack_core/jpack_io.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Uint8List zipOf(List<ArchiveFile> files, {int level = 6}) {
  final a = Archive();
  files.forEach(a.add);
  return Uint8List.fromList(ZipEncoder().encodeBytes(a, level: level));
}

void main() {
  late Directory tmp, dest;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('jpack_io_test_');
    dest = Directory(p.join(tmp.path, 'dest'))..createSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  File write(String name, Uint8List bytes) => File(p.join(tmp.path, name))..writeAsBytesSync(bytes);

  test('giải nén bình thường, trả về số byte ghi và đọc được manifest', () {
    final f = write(
      'ok.jpack',
      zipOf([
        ArchiveFile.bytes('manifest.json', utf8.encode('{"pack_id":"x"}')),
        ArchiveFile.bytes('media/audio/a.mp3', List.filled(2048, 7)),
      ]),
    );
    expect(readJpackManifest(f.path), {'pack_id': 'x'});
    final n = extractJpack(f.path, dest.path);
    expect(n, 15 + 2048);
    expect(File(p.join(dest.path, 'media/audio/a.mp3')).lengthSync(), 2048);
  });

  test('zip-slip và symlink bị từ chối', () {
    final evil = write('evil.jpack', zipOf([ArchiveFile.bytes('../evil.txt', utf8.encode('x'))]));
    expect(() => extractJpack(evil.path, dest.path), throwsA(isA<PackIoException>()));
    expect(File(p.join(tmp.path, 'evil.txt')).existsSync(), isFalse);
    final link = write('link.jpack', zipOf([ArchiveFile.symlink('media/a.mp3', '/etc/passwd')]));
    expect(() => extractJpack(link.path, dest.path), throwsA(isA<PackIoException>()));
  });

  test('vượt số entry tối đa bị từ chối', () {
    final f = write('many.jpack', zipOf([for (var i = 0; i < 5; i++) ArchiveFile.bytes('data/f$i.json', utf8.encode('[]'))]));
    expect(() => extractJpack(f.path, dest.path, maxEntryCount: 4), throwsA(isA<PackIoException>()));
  });

  test('vượt dung lượng khai báo bị từ chối trước khi ghi', () {
    final f = write('big.jpack', zipOf([ArchiveFile.bytes('media/a.bin', Uint8List(10000))]));
    expect(() => extractJpack(f.path, dest.path, maxBytes: 5000), throwsA(isA<PackIoException>()));
    expect(Directory(p.join(dest.path, 'media')).existsSync(), isFalse);
  });

  test('zip bomb khai man size: đếm byte thực ghi và dừng khi vượt giới hạn', () {
    // Nén 200 KB số 0 rất nhỏ, rồi sửa size khai báo (local + central header) thành 100 byte.
    final raw = zipOf([ArchiveFile.bytes('media/bomb.bin', Uint8List(200 * 1024))]);
    final bytes = Uint8List.fromList(raw);
    final bd = ByteData.sublistView(bytes);
    var patched = 0;
    for (var i = 0; i + 4 <= bytes.length; i++) {
      final sig = bd.getUint32(i, Endian.little);
      if (sig == 0x04034b50 && i + 26 <= bytes.length) {
        // local header: uncompressed size ở offset 22 (nếu không dùng data descriptor)
        if (bd.getUint32(i + 22, Endian.little) == 200 * 1024) {
          bd.setUint32(i + 22, 100, Endian.little);
          patched++;
        }
      } else if (sig == 0x02014b50 && i + 28 <= bytes.length) {
        if (bd.getUint32(i + 24, Endian.little) == 200 * 1024) {
          bd.setUint32(i + 24, 100, Endian.little);
          patched++;
        }
      }
    }
    expect(patched, greaterThan(0), reason: 'phải sửa được header để mô phỏng zip bomb');
    final f = write('bomb.jpack', bytes);
    // Khai báo 100 byte qua kiểm tra trước; thực tế: archive chặn ở size khai báo, bộ đếm byte thực ghi là lớp bảo vệ thứ hai.
    expect(
      () => extractJpack(f.path, dest.path, maxBytes: 1024),
      throwsA(isA<PackIoException>().having((e) => e.toString(), 'message', anyOf(contains('zip bomb'), contains('larger than')))),
    );
    final out = File(p.join(dest.path, 'media/bomb.bin'));
    if (out.existsSync()) {
      expect(out.lengthSync(), lessThan(200 * 1024), reason: 'không được ghi hết 200 KB');
    }
  });

  test('tổng byte thực ghi cộng dồn giữa các entry', () {
    final f = write(
      'sum.jpack',
      zipOf([
        ArchiveFile.bytes('media/a.bin', Uint8List(600)),
        ArchiveFile.bytes('media/b.bin', Uint8List(600)),
      ]),
    );
    expect(() => extractJpack(f.path, dest.path, maxBytes: 1000), throwsA(isA<PackIoException>()));
  });

  test('file không phải zip / thiếu manifest → PackIoException', () {
    final junk = write('junk.jpack', Uint8List.fromList(List.generate(500, (i) => i % 256)));
    expect(() => extractJpack(junk.path, dest.path), throwsA(isA<PackIoException>()));
    expect(() => readJpackManifest(junk.path), throwsA(isA<PackIoException>()));
    final nomf = write('nomf.jpack', zipOf([ArchiveFile.bytes('data/a.json', utf8.encode('[]'))]));
    expect(() => readJpackManifest(nomf.path), throwsA(isA<PackIoException>()));
  });
}
