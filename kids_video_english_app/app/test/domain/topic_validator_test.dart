import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/domain/logic/topic_validator.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';

import 'test_topics.dart';

void main() {
  group('VideoTopic.fromJson', () {
    test('đọc hợp lệ và bỏ qua field lạ', () {
      final t = validTopic();
      expect(t.id, 't02_colors');
      expect(t.words, hasLength(5));
      expect(t.video, 'video.mp4');
      expect(t.origin, TopicOrigin.builtIn);
    });

    test('video thiếu/null → null', () {
      final j = validTopicJson()..remove('video');
      expect(VideoTopic.fromJson(j).video, isNull);
      j['video'] = null;
      expect(VideoTopic.fromJson(j).video, isNull);
    });

    test('sai kiểu → FormatException', () {
      expect(() => VideoTopic.fromJson([]), throwsFormatException);
      expect(
        () => VideoTopic.fromJson(validTopicJson()..['id'] = 5),
        throwsFormatException,
      );
      expect(
        () => VideoTopic.fromJson(validTopicJson()..['order'] = 'x'),
        throwsFormatException,
      );
      expect(
        () => VideoTopic.fromJson(validTopicJson()..['words'] = 'x'),
        throwsFormatException,
      );
      expect(
        () => VideoTopic.fromJson(validTopicJson()..['stickers'] = [1]),
        throwsFormatException,
      );
      expect(
        () => VideoTopic.fromJson(validTopicJson()..['words'] = [1]),
        throwsFormatException,
      );
      expect(
        () => VideoTopic.fromJson(validTopicJson()..remove('schema_version')),
        throwsFormatException,
      );
    });
  });

  group('TopicValidator.validate', () {
    test('hợp lệ → không lỗi', () {
      expect(TopicValidator.validate(validTopic()), isEmpty);
    });

    test('id không an toàn', () {
      for (final id in ['', 'T01', 'a-b', '../x', 'a b', 'a' * 41]) {
        final t = VideoTopic.fromJson(validTopicJson()..['id'] = id);
        expect(TopicValidator.validate(t), isNotEmpty, reason: id);
      }
      expect(TopicValidator.isSafeTopicId('a' * 40), isTrue);
    });

    test('schema_version khác 1', () {
      final t = VideoTopic.fromJson(validTopicJson()..['schema_version'] = 2);
      expect(TopicValidator.validate(t).single, contains('phiên bản'));
    });

    test('biên số từ 4..30', () {
      expect(TopicValidator.validate(validTopic(words: 3)), isNotEmpty);
      expect(TopicValidator.validate(validTopic(words: 4)), isEmpty);
      expect(TopicValidator.validate(validTopic(words: 30)), isEmpty);
      expect(TopicValidator.validate(validTopic(words: 31)), isNotEmpty);
    });

    test('word.id trùng, text rỗng', () {
      final j = validTopicJson();
      final words = (j['words'] as List).cast<Map<String, Object?>>();
      words[1]['id'] = words[0]['id'];
      words[2]['text'] = '  ';
      final errs = TopicValidator.validate(VideoTopic.fromJson(j));
      expect(errs.any((e) => e.contains('trùng')), isTrue);
      expect(errs.any((e) => e.contains('trống')), isTrue);
    });

    test('số sticker 1..4', () {
      var j = validTopicJson()..['stickers'] = <String>[];
      expect(TopicValidator.validate(VideoTopic.fromJson(j)), isNotEmpty);
      j = validTopicJson()
        ..['stickers'] = [for (var i = 0; i < 5; i++) 'images/s$i.png'];
      expect(TopicValidator.validate(VideoTopic.fromJson(j)), isNotEmpty);
      j = validTopicJson()
        ..['stickers'] = [for (var i = 0; i < 4; i++) 'images/s$i.png'];
      expect(TopicValidator.validate(VideoTopic.fromJson(j)), isEmpty);
    });

    test('isSafeRelativePath', () {
      for (final ok in ['a.png', 'images/words/a.png']) {
        expect(TopicValidator.isSafeRelativePath(ok), isTrue, reason: ok);
      }
      for (final bad in [
        '',
        ' ',
        '/abs.png',
        'C:/x.png',
        'c:x.png',
        '../x.png',
        'a/../b.png',
        r'a\b.png',
        'a\u0000b',
        './a.png',
        'a//b.png',
      ]) {
        expect(TopicValidator.isSafeRelativePath(bad), isFalse, reason: bad);
      }
    });

    test('đường dẫn độc hại trong topic bị báo', () {
      final j = validTopicJson()..['icon'] = '../icon.png';
      expect(TopicValidator.validate(VideoTopic.fromJson(j)), isNotEmpty);
    });
  });

  group('TopicValidator.validateFiles', () {
    Set<String> allFiles(VideoTopic t) => {
      t.icon,
      ?t.video,
      ...t.stickers,
      for (final w in t.words) ...[w.image, ?w.audio],
    };

    test('đủ file → không lỗi', () {
      final t = validTopic();
      expect(TopicValidator.validateFiles(t, allFiles(t)), isEmpty);
    });

    test('thiếu icon/ảnh/sticker bắt buộc', () {
      final t = validTopic();
      for (final missing in [t.icon, t.stickers.first, t.words.first.image]) {
        final files = allFiles(t)..remove(missing);
        expect(TopicValidator.validateFiles(t, files), isNotEmpty);
      }
    });

    test('video/audio khai báo mà thiếu → lỗi; không khai báo → hợp lệ', () {
      final t = validTopic();
      expect(
        TopicValidator.validateFiles(t, allFiles(t)..remove('video.mp4')),
        isNotEmpty,
      );
      expect(
        TopicValidator.validateFiles(
          t,
          allFiles(t)..remove('audio/words/w0.mp3'),
        ),
        isNotEmpty,
      );
      final j = validTopicJson()..remove('video');
      for (final w in (j['words'] as List).cast<Map<String, Object?>>()) {
        w.remove('audio');
      }
      final t2 = VideoTopic.fromJson(j);
      expect(TopicValidator.validateFiles(t2, allFiles(t2)), isEmpty);
    });
  });
}
