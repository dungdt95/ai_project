import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/data/media_resolver.dart';
import 'package:kids_video_english/data/topic_repository.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';
import 'package:path/path.dart' as p;

import '../domain/test_topics.dart';

void main() {
  late Directory tmp;
  late Directory root;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('repo_test_');
    root = Directory(p.join(tmp.path, 'packs'))..createSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  void writePack(String dir, Object json) {
    final d = Directory(p.join(root.path, dir))..createSync(recursive: true);
    File(p.join(d.path, 'topic.json')).writeAsStringSync(jsonEncode(json));
  }

  DefaultTopicRepository repo(Map<String, String> assets, {Directory? packs}) =>
      DefaultTopicRepository(
        assetLoader: (path) async =>
            assets[path] ?? (throw StateError('missing $path')),
        packsRoot: packs ?? root,
        builtInAssets: assets.keys.toList(),
      );

  String builtIn(String id, int order) =>
      jsonEncode(validTopicJson(id: id)..['order'] = order);

  test('built-in + pack, sắp theo order rồi id', () async {
    writePack('t05_b', validTopicJson(id: 't05_b')..['order'] = 5);
    writePack('t05_a', validTopicJson(id: 't05_a')..['order'] = 5);
    final c = await repo({'a1': builtIn('t01_hello', 1)}).loadAll();
    expect(c.topics.map((t) => t.id), ['t01_hello', 't05_a', 't05_b']);
    expect(c.topics.first.origin, TopicOrigin.builtIn);
    expect(c.topics.last.origin, TopicOrigin.pack);
    expect(c.topics.last.baseDir, p.join(root.path, 't05_b'));
    expect(c.issues, isEmpty);
  });

  test(
    'pack ghi đè built-in trùng id; gỡ pack thì hiện lại built-in',
    () async {
      writePack('t01_hello', validTopicJson(id: 't01_hello')..['order'] = 1);
      final r = repo({'a1': builtIn('t01_hello', 1)});
      var c = await r.loadAll();
      expect(c.topics.single.origin, TopicOrigin.pack);
      Directory(p.join(root.path, 't01_hello')).deleteSync(recursive: true);
      c = await r.loadAll();
      expect(c.topics.single.origin, TopicOrigin.builtIn);
    },
  );

  test(
    'bỏ qua .tmp_/.old_, gói hỏng, id lệch tên thư mục; ghi nhận issue',
    () async {
      writePack('.tmp_t02_colors_1', validTopicJson());
      writePack('.old_t02_colors_1', validTopicJson());
      Directory(p.join(root.path, 'no_json')).createSync();
      final broken = Directory(p.join(root.path, 'broken'))..createSync();
      File(p.join(broken.path, 'topic.json')).writeAsStringSync('{oops');
      writePack('wrongtype', {'schema_version': 1, 'id': 5});
      writePack('mismatch', validTopicJson(id: 't09_other'));
      writePack('invalid', validTopicJson(id: 'invalid', words: 2));
      File(p.join(root.path, 'stray.txt')).writeAsStringSync('x');
      writePack('t02_ok', validTopicJson(id: 't02_ok'));

      final c = await repo({}).loadAll();
      expect(c.topics.map((t) => t.id), ['t02_ok']);
      expect(c.issues, hasLength(5));
    },
  );

  test('built-in lỗi không làm sập', () async {
    final c = await repo({
      'good': builtIn('t01_hello', 1),
      'bad': '{x',
      'invalid': jsonEncode(validTopicJson(id: 'inv', words: 1)),
    }).loadAll();
    expect(c.topics.single.id, 't01_hello');
    expect(c.issues, hasLength(2));
  });

  test('packsRoot chưa tồn tại → chỉ built-in', () async {
    final c = await repo({
      'a': builtIn('t01_hello', 1),
    }, packs: Directory(p.join(tmp.path, 'nope'))).loadAll();
    expect(c.topics, hasLength(1));
  });

  group('MediaResolver', () {
    const r = MediaResolver();
    test('built-in → asset', () {
      expect(
        r.resolve(validTopic(), 'images/a.png'),
        const AssetMedia('assets/images/a.png'),
      );
    });

    test('pack → file trong baseDir', () {
      final t = VideoTopic.fromJson(
        validTopicJson(),
        origin: TopicOrigin.pack,
        baseDir: root.path,
      );
      final m = r.resolve(t, 'images/a.png');
      expect(m, isA<FileMedia>());
      expect(
        (m as FileMedia).filePath,
        p.normalize(p.join(root.path, 'images/a.png')),
      );
    });

    test('đường dẫn độc hại → FormatException / tryResolve null', () {
      final t = VideoTopic.fromJson(
        validTopicJson(),
        origin: TopicOrigin.pack,
        baseDir: root.path,
      );
      for (final bad in ['../x', '/etc/passwd', 'C:/x', 'a/../../x']) {
        expect(() => r.resolve(t, bad), throwsFormatException, reason: bad);
        expect(r.tryResolve(t, bad), isNull);
      }
      expect(r.tryResolve(t, null), isNull);
    });

    test('pack không có baseDir → lỗi', () {
      final t = VideoTopic.fromJson(validTopicJson(), origin: TopicOrigin.pack);
      expect(() => r.resolve(t, 'a.png'), throwsFormatException);
    });

    test('tiện ích video/icon/stickers/imageProvider', () {
      final t = validTopic();
      expect(r.video(t), const AssetMedia('assets/video.mp4'));
      expect(r.icon(t), const AssetMedia('assets/icon.png'));
      expect(r.stickers(t), hasLength(2));
      expect(r.wordAudio(t, t.words.first), isNotNull);
      expect(r.imageProvider(null), isNull);
      expect(r.imageProvider(const AssetMedia('assets/a.png')), isNotNull);
      expect(r.imageProvider(FileMedia(p.join(root.path, 'a.png'))), isNotNull);
    });
  });
}
