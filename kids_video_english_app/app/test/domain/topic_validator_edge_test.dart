import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/domain/logic/topic_validator.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';

import 'test_topics.dart';

VideoTopic topic(void Function(Map<String, Object?>) edit, {int words = 5}) {
  final j = validTopicJson(words: words);
  edit(j);
  return VideoTopic.fromJson(j);
}

void main() {
  test('số từ: 3 và 31 lỗi; 4 và 30 hợp lệ', () {
    expect(TopicValidator.validate(validTopic(words: 3)), isNotEmpty);
    expect(TopicValidator.validate(validTopic(words: 31)), isNotEmpty);
    expect(TopicValidator.validate(validTopic(words: 4)), isEmpty);
    expect(TopicValidator.validate(validTopic(words: 30)), isEmpty);
  });

  test('sticker: 0 và 5 lỗi; 1 và 4 hợp lệ', () {
    List<String> s(int n) => [for (var i = 0; i < n; i++) 'images/s$i.png'];
    expect(
      TopicValidator.validate(topic((j) => j['stickers'] = s(0))),
      isNotEmpty,
    );
    expect(
      TopicValidator.validate(topic((j) => j['stickers'] = s(5))),
      isNotEmpty,
    );
    expect(
      TopicValidator.validate(topic((j) => j['stickers'] = s(1))),
      isEmpty,
    );
    expect(
      TopicValidator.validate(topic((j) => j['stickers'] = s(4))),
      isEmpty,
    );
  });

  test('id: biên 40/41 ký tự, hoa, dấu, ký tự đặc biệt', () {
    expect(TopicValidator.isSafeTopicId('a' * 40), isTrue);
    expect(TopicValidator.isSafeTopicId('a' * 41), isFalse);
    for (final id in ['', 'A', 'màu', 'a-b', 'a b', '../a', 'a.b', 'a\n']) {
      expect(TopicValidator.isSafeTopicId(id), isFalse, reason: id);
    }
  });

  test('word.id trùng, text rỗng/khoảng trắng', () {
    final dup = topic((j) {
      final w = j['words']! as List;
      (w[1] as Map)['id'] = (w[0] as Map)['id'];
    });
    expect(TopicValidator.validate(dup).join(), contains('trùng'));
    final blank = topic(
      (j) => ((j['words']! as List)[0] as Map)['text'] = '  ',
    );
    expect(TopicValidator.validate(blank).join(), contains('trống'));
  });

  test('video/audio null hợp lệ; video khai báo mà thiếu file → lỗi', () {
    final t = topic((j) {
      j.remove('video');
      for (final w in j['words']! as List) {
        (w as Map).remove('audio');
      }
    });
    expect(TopicValidator.validate(t), isEmpty);
    final files = {t.icon, ...t.stickers, for (final w in t.words) w.image};
    expect(TopicValidator.validateFiles(t, files), isEmpty);

    final full = validTopic();
    final all = {
      full.icon,
      full.video!,
      ...full.stickers,
      for (final w in full.words) ...[w.image, w.audio!],
    };
    expect(TopicValidator.validateFiles(full, all), isEmpty);
    expect(
      TopicValidator.validateFiles(full, all..remove('video.mp4')),
      hasLength(1),
    );
    expect(
      TopicValidator.validateFiles(full, all..remove('audio/words/w0.mp3')),
      hasLength(2),
    );
  });

  test('isSafeRelativePath', () {
    for (final ok in ['a.png', 'a/b/c.png', 'a b/c.png']) {
      expect(TopicValidator.isSafeRelativePath(ok), isTrue, reason: ok);
    }
    for (final bad in [
      '',
      ' ',
      '/a',
      'a/',
      'a//b',
      './a',
      'a/./b',
      '../a',
      'a/../b',
      r'a\b',
      'C:/a',
      'c:a',
      'a\u0000b',
    ]) {
      expect(TopicValidator.isSafeRelativePath(bad), isFalse, reason: bad);
    }
  });

  test('fromJson: field lạ bị bỏ qua, order dạng 2.0 chấp nhận, 2.5 lỗi', () {
    expect(validTopic().id, 't02_colors');
    expect(topic((j) => j['order'] = 2.0).order, 2);
    expect(() => topic((j) => j['order'] = 2.5), throwsFormatException);
    expect(() => topic((j) => j['order'] = '2'), throwsFormatException);
    expect(() => topic((j) => j['stickers'] = [1]), throwsFormatException);
    expect(() => topic((j) => j['words'] = [5]), throwsFormatException);
    expect(() => VideoTopic.fromJson('x'), throwsFormatException);
  });
}
