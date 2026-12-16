import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:kids_video_english/data/progress_storage.dart';
import 'package:kids_video_english/domain/models/topic_progress.dart';

const stickers = ['s1', 's2', 's3'];

void contract(Future<ProgressStorage> Function() make) {
  late ProgressStorage s;
  setUp(() async => s = await make());

  test('mặc định rỗng', () async {
    expect(await s.get('t1'), TopicProgress.empty);
    expect(await s.all(), isEmpty);
  });

  test('markVideoWatched', () async {
    await s.markVideoWatched('t1');
    await s.markVideoWatched('t1');
    expect((await s.get('t1')).videoWatched, isTrue);
    expect((await s.get('t2')).videoWatched, isFalse);
  });

  test('sticker mở lần lượt; đủ rồi thì null', () async {
    expect(await s.recordSession('t1', 2, stickers), 's1');
    expect(await s.recordSession('t1', 2, stickers), 's2');
    expect(await s.recordSession('t1', 2, stickers), 's3');
    expect(await s.recordSession('t1', 2, stickers), isNull);
    expect((await s.get('t1')).unlockedStickers, stickers);
  });

  test('bestStars giữ max, kẹp 0..3', () async {
    await s.recordSession('t1', 3, stickers);
    await s.recordSession('t1', 1, stickers);
    expect((await s.get('t1')).bestStars, 3);
    await s.recordSession('t2', 99, stickers);
    expect((await s.get('t2')).bestStars, 3);
    await s.recordSession('t3', -5, stickers);
    expect((await s.get('t3')).bestStars, 0);
  });

  test('danh sách sticker rỗng → null; xem video không mất sao', () async {
    expect(await s.recordSession('t1', 2, const []), isNull);
    await s.markVideoWatched('t1');
    final p = await s.get('t1');
    expect((p.videoWatched, p.bestStars), (true, 2));
  });

  test('all() trả mọi chủ đề', () async {
    await s.markVideoWatched('a');
    await s.recordSession('b', 2, stickers);
    expect((await s.all()).keys.toSet(), {'a', 'b'});
  });
}

void main() {
  group('InMemoryProgressStorage', () {
    contract(() async => InMemoryProgressStorage());
  });

  group('HiveProgressStorage', () {
    late Directory dir;
    var n = 0;
    setUpAll(() => dir = Directory.systemTemp.createTempSync('hive_test_'));
    tearDownAll(() async {
      await Hive.close();
      dir.deleteSync(recursive: true);
    });
    setUp(() => Hive.init(dir.path));
    tearDown(() async => Hive.close());

    contract(() async {
      Hive.init(dir.path);
      final box = await Hive.openBox<Map>('progress_${n++}');
      return HiveProgressStorage(box);
    });

    test('dữ liệu bền qua lần mở lại box; dữ liệu hỏng → mặc định', () async {
      final box = await Hive.openBox<Map>('persist');
      await HiveProgressStorage(box).recordSession('t1', 2, stickers);
      await box.put('bad', {'bestStars': 'x', 'unlockedStickers': 5});
      await box.close();
      final again = HiveProgressStorage(await Hive.openBox<Map>('persist'));
      expect((await again.get('t1')).bestStars, 2);
      expect((await again.get('t1')).unlockedStickers, ['s1']);
      expect(await again.get('bad'), TopicProgress.empty);
    });
  });
}
