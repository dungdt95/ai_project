import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/data/pack_installer.dart';
import 'package:kids_video_english/data/topic_repository.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';
import 'package:path/path.dart' as p;

import '../domain/test_topics.dart';
import 'pack_installer_test.dart' show validFiles, zipOf;

void main() {
  late Directory tmp;
  late Directory root;
  late PackInstaller installer;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('kvpack_edge_');
    root = Directory(p.join(tmp.path, 'packs'));
    installer = PackInstaller(root, runInIsolate: false);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> expectPackError(Future<Object?> f, [String? part]) =>
      expectLater(
        f,
        throwsA(
          isA<PackException>().having(
            (e) => e.message,
            'message',
            part == null ? isNotEmpty : contains(part),
          ),
        ),
      );

  List<String> leftovers() => root.existsSync()
      ? root
            .listSync()
            .map((e) => p.basename(e.path))
            .where((n) => n.startsWith('.'))
            .toList()
      : [];

  File write(String name, List<int> bytes) =>
      File(p.join(tmp.path, name))..writeAsBytesSync(bytes);

  group('thư mục bọc + zip-slip', () {
    test('thư mục bọc hợp lệ cài đúng, file nằm ở gốc gói', () async {
      final t = await installer.install(
        zipOf(validFiles(prefix: 'my pack/'), dirs: ['my pack']),
      );
      expect(t.id, 't02_colors');
      final dir = p.join(root.path, 't02_colors');
      expect(File(p.join(dir, 'topic.json')).existsSync(), isTrue);
      expect(Directory(p.join(dir, 'my pack')).existsSync(), isFalse);
    });

    test('zip-slip trong thư mục bọc bị từ chối, không ghi gì', () async {
      for (final evil in [
        'pack/../../evil.txt',
        'pack/../evil.txt',
        r'pack\..\..\evil.txt',
        'pack/a/../../../evil.txt',
      ]) {
        final files = validFiles(prefix: 'pack/')..[evil] = [1];
        await expectPackError(installer.install(zipOf(files)), 'không an toàn');
      }
      expect(File(p.join(tmp.path, 'evil.txt')).existsSync(), isFalse);
      expect(File(p.join(root.path, 'evil.txt')).existsSync(), isFalse);
      expect(root.existsSync() ? root.listSync() : [], isEmpty);
    });

    test('entry tên C:/x, c:\\x, \\..\\x, //x, \\\\server\\x', () async {
      for (final evil in [
        'C:/x',
        r'C:\x',
        'c:x',
        r'\..\x',
        '//x',
        r'\\server\share\x',
        '/etc/passwd',
      ]) {
        final files = validFiles()..[evil] = [1];
        await expectPackError(installer.install(zipOf(files)), 'không an toàn');
      }
      expect(root.existsSync() ? root.listSync() : [], isEmpty);
    });

    test('entry là thư mục có tên độc hại cũng bị từ chối', () async {
      final files = validFiles();
      await expectPackError(
        installer.install(zipOf(files, dirs: ['../evil_dir'])),
        'không an toàn',
      );
      expect(Directory(p.join(tmp.path, 'evil_dir')).existsSync(), isFalse);
    });
  });

  group('topic.json bất thường', () {
    test('không phải UTF-8', () async {
      final files = validFiles()..['topic.json'] = [0xFF, 0xFE, 0xC3, 0x28];
      await expectPackError(installer.install(zipOf(files)), 'topic.json');
      expect(root.existsSync() ? root.listSync() : [], isEmpty);
    });

    test('rỗng, null, chuỗi, số, mảng → không phải object', () async {
      for (final raw in ['', 'null', '"str"', '42', '[]', '[{"id":"x"}]']) {
        final files = validFiles()..['topic.json'] = utf8.encode(raw);
        await expectPackError(installer.install(zipOf(files)), 'topic.json');
      }
      expect(leftovers(), isEmpty);
    });

    test('quá lớn (> 1 MB)', () async {
      final big = jsonEncode(validTopicJson()..['pad'] = 'x' * (1024 * 1024));
      final files = validFiles()..['topic.json'] = utf8.encode(big);
      await expectPackError(installer.install(zipOf(files)), 'quá lớn');
    });

    test('thiếu trường bắt buộc / sai kiểu từng trường', () async {
      for (final key in ['schema_version', 'id', 'order', 'title_en', 'icon']) {
        final j = validTopicJson()..remove(key);
        final files = validFiles()..['topic.json'] = utf8.encode(jsonEncode(j));
        await expectPackError(installer.install(zipOf(files)), key);
      }
      final j = validTopicJson()..['stickers'] = 'x';
      final files = validFiles()..['topic.json'] = utf8.encode(jsonEncode(j));
      await expectPackError(installer.install(zipOf(files)), 'stickers');
    });

    test('schema_version khác 1 bị từ chối', () async {
      final j = validTopicJson()..['schema_version'] = 2;
      await expectPackError(
        installer.install(zipOf(validFiles(json: j))),
        'phiên bản',
      );
    });

    test('đường dẫn không an toàn khai báo trong topic.json', () async {
      for (final bad in ['../icon.png', '/abs.png', r'a\b.png', 'C:/i.png']) {
        final j = validTopicJson()..['icon'] = bad;
        final files = validFiles()
          ..['topic.json'] = utf8.encode(jsonEncode(j))
          ..['icon.png'] = [1];
        await expectPackError(installer.install(zipOf(files)));
      }
    });

    test('tiếng Việt có dấu trong topic.json được giữ nguyên', () async {
      final t = await installer.install(zipOf(validFiles()));
      expect(t.titleVi, 'Màu sắc');
      expect(t.words.first.vi, 'Từ 0');
    });
  });

  group('giới hạn', () {
    test('maxEntries: đúng bằng giới hạn thì qua, vượt 1 thì lỗi', () async {
      final bytes = zipOf(validFiles());
      final n = ZipDecoder().decodeBytes(bytes).length;
      final ok = PackInstaller(root, maxEntries: n, runInIsolate: false);
      await ok.install(bytes);
      final over = PackInstaller(root, maxEntries: n - 1, runInIsolate: false);
      await expectPackError(over.install(bytes), 'quá nhiều');
    });

    test('mặc định 2000 entry và 200 MB', () {
      expect(PackInstaller.defaultMaxEntries, 2000);
      expect(PackInstaller.defaultMaxUncompressedBytes, 200 * 1024 * 1024);
    });

    test('2001 entry thật → lỗi, không tạo thư mục gói', () async {
      final files = <String, List<int>>{
        ...validFiles(),
        for (var i = 0; i < 2000; i++) 'f/$i.txt': [1],
      };
      await expectPackError(installer.install(zipOf(files)), 'quá nhiều');
      expect(root.existsSync() ? root.listSync() : [], isEmpty);
    });

    test('đúng bằng giới hạn dung lượng thì qua', () async {
      final files = validFiles();
      final total = files.values.fold<int>(0, (a, b) => a + b.length);
      final ok = PackInstaller(
        root,
        maxUncompressedBytes: total,
        runInIsolate: false,
      );
      await ok.install(zipOf(files));
      final over = PackInstaller(
        Directory(p.join(tmp.path, 'p2')),
        maxUncompressedBytes: total - 1,
        runInIsolate: false,
      );
      await expectPackError(over.install(zipOf(files)), 'quá lớn');
    });
  });

  group('ghi đè và lỗi giữa chừng', () {
    test('lỗi khi ghi (xung đột file/thư mục) → bản cũ nguyên vẹn, không rác', () async {
      await installer.install(zipOf(validFiles(mark: 'old')));
      final dir = p.join(root.path, 't02_colors');
      final before =
          Directory(dir)
              .listSync(recursive: true)
              .whereType<File>()
              .map((f) => p.relative(f.path, from: dir))
              .toList()
            ..sort();

      // "extra" vừa là file vừa là thư mục cha → lỗi hệ thống tệp khi giải nén.
      final bad = validFiles(mark: 'new')
        ..['extra'] = [1]
        ..['extra/y.txt'] = [2];
      await expectPackError(installer.install(zipOf(bad)));

      expect(
        File(p.join(dir, 'icon.png')).readAsStringSync(),
        'old',
        reason: 'bản cũ phải còn nguyên',
      );
      final after =
          Directory(dir)
              .listSync(recursive: true)
              .whereType<File>()
              .map((f) => p.relative(f.path, from: dir))
              .toList()
            ..sort();
      expect(after, before);
      expect(leftovers(), isEmpty);
      expect(installer.isInstalled('t02_colors'), isTrue);
    });

    test('lỗi giữa chừng khi chưa có bản cũ → không để lại gì', () async {
      final bad = validFiles()
        ..['extra'] = [1]
        ..['extra/y.txt'] = [2];
      await expectPackError(installer.install(zipOf(bad)));
      expect(installer.isInstalled('t02_colors'), isFalse);
      expect(root.listSync(), isEmpty);
    });

    test(
      'ghi đè hai lần liên tiếp: chỉ còn bản mới nhất, không file cũ',
      () async {
        await installer.install(
          zipOf(validFiles(mark: 'v1')..['only_v1.txt'] = [1]),
        );
        await installer.install(zipOf(validFiles(mark: 'v2')));
        final dir = p.join(root.path, 't02_colors');
        expect(File(p.join(dir, 'icon.png')).readAsStringSync(), 'v2');
        expect(File(p.join(dir, 'only_v1.txt')).existsSync(), isFalse);
        expect(leftovers(), isEmpty);
      },
    );

    test('cài gói đè built-in rồi gỡ → built-in hiện lại', () async {
      final repo = DefaultTopicRepository(
        assetLoader: (_) async => jsonEncode(
          validTopicJson()
            ..['title_en'] = 'BuiltIn'
            ..['order'] = 2,
        ),
        packsRoot: root,
        builtInAssets: const ['a'],
      );
      var c = await repo.loadAll();
      expect(c.topics.single.titleEn, 'BuiltIn');
      await installer.install(zipOf(validFiles()));
      c = await repo.loadAll();
      expect(c.topics.single.origin, TopicOrigin.pack);
      expect(c.topics.single.titleEn, 'Colors');
      await installer.uninstall('t02_colors');
      c = await repo.loadAll();
      expect(c.topics.single.origin, TopicOrigin.builtIn);
      expect(c.issues, isEmpty);
    });

    test(
      'rác .tmp_/.old_ cạnh gói đã cài không ảnh hưởng listInstalled',
      () async {
        await installer.install(zipOf(validFiles()));
        for (final n in ['.tmp_t02_colors_1', '.old_t02_colors_1']) {
          final d = Directory(p.join(root.path, n))..createSync();
          File(p.join(d.path, 'topic.json'))
              .writeAsStringSync(jsonEncode(validTopicJson()));
        }
        final list = await installer.listInstalled();
        expect(list.map((t) => t.id), ['t02_colors']);
      },
    );
  });

  group('installFromFile', () {
    test('đuôi sai → PackException (cả isolate)', () async {
      final f = write('a.txt', zipOf(validFiles()));
      await expectPackError(installer.installFromFile(f.path), '.kvpack');
      await expectPackError(
        PackInstaller(root).installFromFile(f.path),
        '.kvpack',
      );
    });

    test('không có đuôi', () async {
      final f = write('noext', zipOf(validFiles()));
      await expectPackError(installer.installFromFile(f.path), '.kvpack');
    });

    test('file không tồn tại', () async {
      await expectPackError(
        installer.installFromFile(p.join(tmp.path, 'none.kvpack')),
        'Không tìm thấy',
      );
    });

    test('đuôi đúng nhưng nội dung không phải zip', () async {
      final f = write('fake.kvpack', utf8.encode('hello world, not a zip'));
      await expectPackError(installer.installFromFile(f.path), 'không phải');
      expect(root.existsSync() ? root.listSync() : [], isEmpty);
    });

    test('file rỗng', () async {
      final f = write('empty.zip', const []);
      await expectPackError(installer.installFromFile(f.path));
    });

    test(
      'runInIsolate: true — không phải zip / không tồn tại / đuôi sai',
      () async {
        final iso = PackInstaller(root);
        await expectPackError(
          iso.installFromFile(write('x.zip', [1, 2, 3, 4, 5, 6]).path),
          'không phải',
        );
        await expectPackError(
          iso.installFromFile(p.join(tmp.path, 'nope.zip')),
          'Không tìm thấy',
        );
      },
    );

    test('runInIsolate: true — zip-slip và ghi đè giữ bản cũ', () async {
      final iso = PackInstaller(root);
      await iso.installFromFile(
        write('ok.kvpack', zipOf(validFiles(mark: 'old'))).path,
      );
      final evil = write(
        'evil.kvpack',
        zipOf(validFiles(mark: 'new')..['../x.txt'] = [1]),
      );
      await expectPackError(iso.installFromFile(evil.path), 'không an toàn');
      expect(
        File(p.join(root.path, 't02_colors', 'icon.png')).readAsStringSync(),
        'old',
      );
      expect(leftovers(), isEmpty);
    });

    test('runInIsolate: true — maxEntries được truyền sang isolate', () async {
      final iso = PackInstaller(root, maxEntries: 2);
      await expectPackError(
        iso.installFromFile(write('m.zip', zipOf(validFiles())).path),
        'quá nhiều',
      );
    });

    test('thư mục bọc qua installFromFile (isolate)', () async {
      final f = write('w.kvpack', zipOf(validFiles(prefix: 'w/'), dirs: ['w']));
      final t = await PackInstaller(root).installFromFile(f.path);
      expect(File(p.join(t.baseDir!, 'topic.json')).existsSync(), isTrue);
    });

    test('gói đã cài nạp lại đúng qua scanPacks', () async {
      await installer.installFromFile(
        write('r.kvpack', zipOf(validFiles())).path,
      );
      final scan = await scanPacks(root);
      expect(scan.topics.single.id, 't02_colors');
      expect(scan.issues, isEmpty);
    });
  });

  test('install(Uint8List) với byte rỗng', () async {
    await expectPackError(install0(installer, Uint8List(0)));
  });
}

Future<Object?> install0(PackInstaller i, Uint8List b) => i.install(b);
