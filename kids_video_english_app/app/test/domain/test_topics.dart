import 'package:kids_video_english/domain/models/video_topic.dart';

/// JSON topic hợp lệ dùng chung cho test.
Map<String, Object?> validTopicJson({
  String id = 't02_colors',
  int words = 5,
}) => {
  'schema_version': 1,
  'id': id,
  'order': 2,
  'title_en': 'Colors',
  'title_vi': 'Màu sắc',
  'icon': 'icon.png',
  'video': 'video.mp4',
  'extra_unknown': 'bỏ qua',
  'stickers': ['images/stickers/stk_1.png', 'images/stickers/stk_2.png'],
  'words': [
    for (var i = 0; i < words; i++)
      {
        'id': '${id}_w$i',
        'text': 'Word $i',
        'vi': 'Từ $i',
        'image': 'images/words/w$i.png',
        'audio': 'audio/words/w$i.mp3',
      },
  ],
};

VideoTopic validTopic({String id = 't02_colors', int words = 5}) =>
    VideoTopic.fromJson(validTopicJson(id: id, words: words));

List<TopicWord> makeWords(int n) => [
  for (var i = 0; i < n; i++)
    TopicWord(id: 'w$i', text: 'W$i', vi: 'V$i', image: 'images/w$i.png'),
];
