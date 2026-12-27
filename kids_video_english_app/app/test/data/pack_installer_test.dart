import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/data/pack_installer.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';
import 'package:path/path.dart' as p;

import '../domain/test_topics.dart';

Uint8List zipOf(Map<String, List<int>> files, {List<String> dirs = const []}) {
  final a = Archive();
  for (final d in dirs) {
    a.add(ArchiveFile('$d/', 0, <int>[])..isFile = false);
  }
  files.forEach((k, v) => a.add(ArchiveFile(k, v.length, v)));
  return Uint8List.fromList(ZipEncoder().encode(a));
}

/// Gói hợp lệ đầy đủ file, có thể thêm tiền tố thư mục bọc.
Map<String, List<int>> validFiles({
  Map<String, Object?>? json,
  String prefix = '',
  String mark = 'v1',
}) {
  final j = json ?? validTopicJson();
  final t = VideoTopic.fromJson(j);
  final files = <String, List<int>>{
    '${prefix}topic.json': utf8.encode(jsonEncode(j)),
    '$prefix${t.icon}': utf8.encode(mark),
    '$prefix${t.video}': [1, 2, 3],
    for (final s in t.stickers) '$prefix$s': [4],
    for (final w in t.words) ...{
      '$prefix${w.image}': [5],
      '$prefix${w.audio}': [6],
    },
  };
  return files;
}

void main() {
  late Directory tmp;
  late Directory root;
  late PackInstaller installer;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('kvpack_test_');
    root = Directory(p.join(tmp.path, 'packs'));
    installer = PackInstaller(root, runInIsolate: false);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> expectPackError(Future<Object?> f, [String? part]) async {
    await expectLater(
      f,
      throwsA(
        isA<PackException>().having(
          (e) => e.message,
          'message',
          part == null ? isNotEmpty : contains(part),
        ),
      ),
    );
  }

  List<String> leftovers() => root.existsSync()
      ? root
            .listSync()
            .map((e) => p.basename(e.path))
            .where((n) => n.startsWith('.'))
            .toList()
      : [];

  test('cài gói hợp lệ', () async {
    final t = await installer.install(zipOf(validFiles()));
    expect(t.id, 't02_colors');
    expect(t.origin, TopicOrigin.pack);
    expect(t.baseDir, p.join(root.path, 't02_colors'));
    expect(
      File(p.join(root.path, 't02_colors', 'video.mp4')).existsSync(),
      isTrue,
    );
    expect(
      File(p.join(root.path, 't02_colors', 'images/words/w0.png')).existsSync(),
      isTrue,
    );
    expect(installer.isInstalled('t02_colors'), isTrue);
    expect(leftovers(), isEmpty);
    expect((await installer.listInstalled()).single.id, 't02_colors');
  });

  test('gói có một thư mục bọc ngoài + __MACOSX + .DS_Store', () async {
    final files = validFiles(prefix: 'pack/')
      ..['__MACOSX/pack/._topic.json'] = [0]
      ..['pack/.DS_Store'] = [0];
    final t = await installer.install(zipOf(files, dirs: ['pack']));
    expect(t.id, 't02_colors');
    expect(
      File(p.join(root.path, 't02_colors', 'topic.json')).existsSync(),
      isTrue,
    );
    expect(
      File(p.join(root.path, 't02_colors', '.DS_Store')).existsSync(),
      isFalse,
    );
  });

  test('thiếu topic.json', () async {
    final files = validFiles()..remove('topic.json');
    await expectPackError(installer.install(zipOf(files)), 'topic.json');
  });

  test('hai thư mục gốc, không bọc → thiếu topic.json', () async {
    final files = {
      ...validFiles(prefix: 'a/'),
      'b/x.txt': <int>[1],
    };
    await expectPackError(installer.install(zipOf(files)), 'topic.json');
  });

  test('JSON lỗi / sai kiểu', () async {
    final bad = validFiles()..['topic.json'] = utf8.encode('{not json');
    await expectPackError(installer.install(zipOf(bad)), 'topic.json');
    final wrong = validFiles()..['topic.json'] = utf8.encode('[1,2]');
    await expectPackError(installer.install(zipOf(wrong)), 'topic.json');
    final typed = validFiles()
      ..['topic.json'] = utf8.encode(
        jsonEncode(validTopicJson()..['words'] = 5),
      );
    await expectPackError(installer.install(zipOf(typed)), 'words');
  });

  test('không phải zip', () async {
    await expectPackError(
      installer.install(Uint8List.fromList([1, 2, 3, 4, 5])),
      'hợp lệ',
    );
  });

  test('id không an toàn', () async {
    for (final id in ['../evil', 'A_B', 'a/b', '']) {
      final j = validTopicJson()..['id'] = id;
      await expectPackError(
        installer.install(zipOf(validFiles(json: j))),
        'Mã chủ đề',
      );
    }
    expect(root.existsSync() ? root.listSync() : [], isEmpty);
  });

  test('zip-slip: ../x và đường dẫn tuyệt đối', () async {
    for (final evil in [
      '../x.txt',
      'a/../../x.txt',
      '/abs.txt',
      'C:/x.txt',
      r'..\x.txt',
    ]) {
      final files = validFiles()..[evil] = [1];
      await expectPackError(installer.install(zipOf(files)), 'không an toàn');
    }
    expect(File(p.join(tmp.path, 'x.txt')).existsSync(), isFalse);
    expect(leftovers(), isEmpty);
  });

  test('safeEntryPath', () {
    expect(PackInstaller.safeEntryPath('a/./b//c.png'), 'a/b/c.png');
    expect(PackInstaller.safeEntryPath(r'a\b.png'), 'a/b.png');
    expect(PackInstaller.safeEntryPath('../a'), isNull);
    expect(PackInstaller.safeEntryPath('/a'), isNull);
    expect(PackInstaller.safeEntryPath('a\u0000b'), isNull);
    expect(PackInstaller.safeEntryPath('D:\\a'), isNull);
    expect(PackInstaller.safeEntryPath(''), isNull);
    expect(PackInstaller.safeEntryPath('./'), isNull);
  });

  test('quá dung lượng giải nén', () async {
    final small = PackInstaller(
      root,
      maxUncompressedBytes: 10,
      runInIsolate: false,
    );
    await expectPackError(small.install(zipOf(validFiles())), 'quá lớn');
    expect(leftovers(), isEmpty);
    expect(root.existsSync() ? root.listSync() : [], isEmpty);
  });

  test('quá nhiều entry', () async {
    final few = PackInstaller(root, maxEntries: 3, runInIsolate: false);
    await expectPackError(few.install(zipOf(validFiles())), 'quá nhiều');
  });

  test(
    'thiếu file ảnh/icon/sticker khai báo; thiếu video/audio khai báo',
    () async {
      for (final missing in [
        'icon.png',
        'images/words/w1.png',
        'images/stickers/stk_1.png',
        'video.mp4',
        'audio/words/w2.mp3',
      ]) {
        final files = validFiles()..remove(missing);
        await expectPackError(installer.install(zipOf(files)), missing);
      }
      expect(installer.isInstalled('t02_colors'), isFalse);
    },
  );

  test('gói không khai báo video/audio → hợp lệ', () async {
    final j = validTopicJson()..remove('video');
    for (final w in (j['words'] as List).cast<Map<String, Object?>>()) {
      w.remove('audio');
    }
    final files = validFiles(json: validTopicJson())
      ..removeWhere((k, _) => k == 'video.mp4' || k.startsWith('audio/'))
      ..['topic.json'] = utf8.encode(jsonEncode(j));
    final t = await installer.install(zipOf(files));
    expect(t.video, isNull);
  });

  test('schema/số từ sai → báo lỗi cấu trúc', () async {
    final j = validTopicJson(words: 2);
    await expectPackError(
      installer.install(zipOf(validFiles(json: j))),
      'Số từ vựng',
    );
  });

  test('ghi đè giữ bản mới, không để .tmp/.old', () async {
    await installer.install(zipOf(validFiles(mark: 'old')));
    final extra = validFiles(mark: 'new')..['extra_new.txt'] = [9];
    await installer.install(zipOf(extra));
    final dir = p.join(root.path, 't02_colors');
    expect(File(p.join(dir, 'icon.png')).readAsStringSync(), 'new');
    expect(File(p.join(dir, 'extra_new.txt')).existsSync(), isTrue);
    expect(leftovers(), isEmpty);
  });

  test('cài lỗi đè lên bản cũ → giữ nguyên bản cũ, không để .tmp', () async {
    await installer.install(zipOf(validFiles(mark: 'old')));
    final bad = validFiles(mark: 'new')..remove('images/words/w0.png');
    await expectPackError(installer.install(zipOf(bad)));
    expect(
      File(p.join(root.path, 't02_colors', 'icon.png')).readAsStringSync(),
      'old',
    );
    expect(leftovers(), isEmpty);
  });

  test('gỡ gói', () async {
    await installer.install(zipOf(validFiles()));
    expect(await installer.uninstall('t02_colors'), isTrue);
    expect(installer.isInstalled('t02_colors'), isFalse);
    expect(await installer.uninstall('t02_colors'), isFalse);
  });

  test('gỡ id độc hại không đụng ngoài packsRoot', () async {
    final victim = Directory(p.join(tmp.path, 'victim'))..createSync();
    File(p.join(victim.path, 'keep.txt')).writeAsStringSync('x');
    await installer.install(zipOf(validFiles()));
    for (final id in ['..', '../victim', '.', '', '/', 'a/b']) {
      expect(await installer.uninstall(id), isFalse, reason: id);
    }
    expect(File(p.join(victim.path, 'keep.txt')).existsSync(), isTrue);
    expect(installer.isInstalled('t02_colors'), isTrue);
  });

  group('installFromFile / checkPackFile', () {
    File write(String name, List<int> bytes) =>
        File(p.join(tmp.path, name))..writeAsBytesSync(bytes);

    test('cài từ file .kvpack (cả chạy trong isolate)', () async {
      final f = write('t.kvpack', zipOf(validFiles()));
      final t = await installer.installFromFile(f.path);
      expect(t.id, 't02_colors');
      final iso = PackInstaller(Directory(p.join(tmp.path, 'p2')));
      final t2 = await iso.installFromFile(f.path);
      expect(File(p.join(t2.baseDir!, 'video.mp4')).existsSync(), isTrue);
    });

    test('lỗi từ isolate vẫn là PackException', () async {
      final f = write('bad.zip', zipOf(validFiles()..remove('topic.json')));
      await expectPackError(
        PackInstaller(root).installFromFile(f.path),
        'topic.json',
      );
    });

    test('đuôi sai, magic sai, file không tồn tại, file ngắn', () async {
      expect(
        () => PackInstaller.checkPackFile(
          write('a.txt', zipOf(validFiles())).path,
        ),
        throwsA(isA<PackException>()),
      );
      expect(
        () => PackInstaller.checkPackFile(
          write('b.kvpack', [1, 2, 3, 4, 5]).path,
        ),
        throwsA(isA<PackException>()),
      );
      expect(
        () => PackInstaller.checkPackFile(write('c.zip', [0x50, 0x4B]).path),
        throwsA(isA<PackException>()),
      );
      expect(
        () => PackInstaller.checkPackFile(p.join(tmp.path, 'none.zip')),
        throwsA(isA<PackException>()),
      );
      PackInstaller.checkPackFile(write('d.ZIP', zipOf(validFiles())).path);
    });

    test('zip hỏng giữa chừng → PackException', () async {
      final bytes = zipOf(validFiles());
      final f = write('trunc.kvpack', bytes.sublist(0, bytes.length ~/ 2));
      await expectPackError(installer.installFromFile(f.path));
    });
  });
}
