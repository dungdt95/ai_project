import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

import 'support/fixture.dart';

Map<String, Object?> _validExtras() => {
  'dialogue': [
    {
      'speaker': 'A',
      'jp': 'ここで{写真|しゃしん}を{撮|と}ってもいいですか。',
      'vi': 'Tôi chụp ảnh ở đây được không?',
      'highlight': '撮ってもいいですか',
      'audio_ref': 'media/audio/tp_g_1_d1.mp3',
    },
    {'speaker': 'B', 'jp': 'はい、いいですよ。', 'vi': 'Vâng, được chứ.'},
  ],
  'morph_steps': [
    {
      'label': 'Nhóm I',
      'steps': ['{撮|と}る', '{撮|と}って', '{撮|と}ってもいいです'],
    },
  ],
  'common_mistakes': [
    {'wrong_jp': '{撮|と}るもいいです。', 'right_jp': '{撮|と}ってもいいです。', 'reason_vi': 'Phải chia thể て.'},
  ],
  'mini_drills': [
    {
      'type': 'build',
      'chunks': ['ここで', '{写真|しゃしん}を', '{撮|と}っても', 'いいですか。'],
      'vi': 'Chụp ảnh ở đây được không?',
      'explanation_vi': 'Vて + もいいですか.',
    },
    {
      'type': 'cloze',
      'prompt_jp': 'ここで{写真|しゃしん}を（　）いいですか。',
      'hint_vi': 'xin phép',
      'options': ['{撮|と}るも', '{撮|と}っても', '{撮|と}らなくても'],
      'correct_index': 1,
      'explanation_vi': 'Dùng thể て.',
    },
    {
      'type': 'spot_error',
      'sentence_chunks': ['ここで', '{写真|しゃしん}を', '{撮|と}るも', 'いいですか。'],
      'error_index': 2,
      'correction': '{撮|と}っても',
      'explanation_vi': 'Thiếu thể て.',
    },
  ],
};

PackFixture _withExtras([void Function(Map<String, Object?> g)? tweak]) {
  final f = PackFixture();
  f.grammar[0].addAll(_validExtras());
  f.media.add('media/audio/tp_g_1_d1.mp3');
  if (tweak != null) tweak(f.grammar[0]);
  return f;
}

List<Map<String, Object?>> _list(Map<String, Object?> g, String key) => (g[key]! as List).cast<Map<String, Object?>>();

void main() {
  void expectError(PackFixture f, String fragment) {
    final errs = f.errors();
    expect(errs.where((e) => e.contains(fragment)), isNotEmpty, reason: 'lỗi hiện có: $errs');
  }

  group('tương thích ngược', () {
    test('gói không có trường mới: hợp lệ, extras = null, highlight = null', () {
      final f = PackFixture();
      final r = f.validate();
      expect(r.errors, isEmpty);
      final g = r.content!.grammars.single;
      expect(g.extras, isNull);
      expect(g.examples.single.highlight, isNull);
      expect(g.toJson().keys, isNot(contains('dialogue')));
      expect(g.examples.single.toJson().keys, isNot(contains('highlight')));
    });

    test('gói có đủ trường mới: hợp lệ và đọc đúng', () {
      final f = _withExtras();
      final r = f.validate();
      expect(r.errors, isEmpty, reason: r.errors.join('\n'));
      final x = r.content!.grammars.single.extras!;
      expect(x.dialogue, hasLength(2));
      expect(x.dialogue.first.highlight, '撮ってもいいですか');
      expect(x.morphSteps.single.steps, hasLength(3));
      expect(x.commonMistakes, hasLength(1));
      expect(x.miniDrills.map((d) => d.type), ['build', 'cloze', 'spot_error']);
      expect(r.content!.mediaRefs, contains('media/audio/tp_g_1_d1.mp3'));
    });

    test('extras khứ hồi qua toJson → Grammar.fromJson', () {
      final g = _withExtras().validate().content!.grammars.single;
      final back = Grammar.fromJson(g.toJson());
      expect(back.extras!.toJson(), g.extras!.toJson());
    });

    test('mảng rỗng = không có extras', () {
      final f = PackFixture()..grammar[0].addAll({'dialogue': [], 'mini_drills': []});
      final r = f.validate();
      expect(r.errors, isEmpty);
      expect(r.content!.grammars.single.extras, isNull);
    });
  });

  group('Example.highlight', () {
    test('là chuỗi con của câu đã bỏ ruby → hợp lệ', () {
      final f = PackFixture();
      (f.grammar[0]['examples']! as List).cast<Map<String, Object?>>().first['highlight'] = '撮ってもいい';
      expect(f.errors(), isEmpty);
    });

    test('không phải chuỗi con → lỗi có đường dẫn', () {
      final f = PackFixture();
      (f.grammar[0]['examples']! as List).cast<Map<String, Object?>>().first['highlight'] = 'てはいけません';
      expectError(f, 'data/grammar.json [0].examples[0].highlight: highlight "てはいけません" không phải chuỗi con');
    });

    test('highlight viết dạng ruby (chứa { }) không khớp bản đã bỏ ruby → lỗi', () {
      final f = PackFixture();
      (f.grammar[0]['examples']! as List).cast<Map<String, Object?>>().first['highlight'] = '{撮|と}ってもいい';
      expectError(f, 'examples[0].highlight');
    });

    test('highlight rỗng → lỗi', () {
      final f = PackFixture();
      (f.grammar[0]['examples']! as List).cast<Map<String, Object?>>().first['highlight'] = '  ';
      expectError(f, 'examples[0].highlight: highlight không được để trống');
    });

    test('sai kiểu → lỗi kiểu, không ném', () {
      final f = PackFixture();
      f.grammar[0]['examples'] = [
        {'jp': 'これは本です。', 'vi': 'x', 'highlight': 5},
      ];
      expectError(f, 'examples[0].highlight: phải là chuỗi');
    });
  });

  group('dialogue', () {
    test('ruby sai ở jp', () {
      final f = _withExtras((g) => _list(g, 'dialogue')[0]['jp'] = '{写真|しゃしん');
      expectError(f, 'data/grammar.json [0].dialogue[0].jp: ruby không hợp lệ');
    });

    test('highlight không thuộc câu', () {
      final f = _withExtras((g) => _list(g, 'dialogue')[1]['highlight'] = 'ですか');
      expectError(f, 'data/grammar.json [0].dialogue[1].highlight:');
    });

    test('audio_ref trỏ file thiếu / sai đuôi', () {
      final f = _withExtras((g) => _list(g, 'dialogue')[0]['audio_ref'] = 'media/audio/none.mp3');
      expectError(f, 'data/grammar.json [0].dialogue[0].audio_ref: file không tồn tại');
      final f2 = _withExtras((g) => _list(g, 'dialogue')[0]['audio_ref'] = 'media/../x.mp3');
      expectError(f2, 'data/grammar.json [0].dialogue[0].audio_ref:');
    });

    test('thiếu speaker/jp/vi', () {
      final f = _withExtras((g) => _list(g, 'dialogue')[1].remove('speaker'));
      expectError(f, 'data/grammar.json [0].dialogue[1].speaker: thiếu trường bắt buộc');
    });
  });

  group('morph_steps', () {
    test('ít hơn 2 bước', () {
      final f = _withExtras((g) => _list(g, 'morph_steps')[0]['steps'] = ['{撮|と}る']);
      expectError(f, 'data/grammar.json [0].morph_steps[0].steps: cần ít nhất 2 bước');
    });

    test('ruby sai trong bước', () {
      final f = _withExtras((g) => _list(g, 'morph_steps')[0]['steps'] = ['{撮|と}る', '{撮と}って']);
      expectError(f, '[0].morph_steps[0].steps[1]: ruby không hợp lệ');
    });
  });

  group('common_mistakes', () {
    test('ruby sai ở wrong_jp / right_jp, thiếu reason_vi', () {
      final f = _withExtras((g) {
        _list(g, 'common_mistakes')[0]
          ..['wrong_jp'] = '{撮|と るも'
          ..['right_jp'] = '{撮|と}}って'
          ..remove('reason_vi');
      });
      expectError(f, '[0].common_mistakes[0].wrong_jp: ruby không hợp lệ');
      expectError(f, '[0].common_mistakes[0].right_jp: ruby không hợp lệ');
      expectError(f, '[0].common_mistakes[0].reason_vi: thiếu trường bắt buộc');
    });
  });

  group('mini_drills', () {
    Map<String, Object?> drill(Map<String, Object?> g, int i) => _list(g, 'mini_drills')[i];

    test('type lạ → lỗi', () {
      final f = _withExtras((g) => drill(g, 0)['type'] = 'match');
      expectError(f, 'data/grammar.json [0].mini_drills[0].type: loại drill "match" không hợp lệ');
    });

    test('thiếu type → lỗi', () {
      final f = _withExtras((g) => drill(g, 0).remove('type'));
      expectError(f, '[0].mini_drills[0].type: thiếu trường bắt buộc');
    });

    test('build: dưới 3 mảnh', () {
      final f = _withExtras((g) => drill(g, 0)['chunks'] = ['ここで', 'いいですか。']);
      expectError(f, '[0].mini_drills[0].chunks: cần ít nhất 3 mảnh');
    });

    test('build: ruby sai trong mảnh', () {
      final f = _withExtras((g) => drill(g, 0)['chunks'] = ['ここで', '{写真|しゃしん', 'いいですか。']);
      expectError(f, '[0].mini_drills[0].chunks[1]: ruby không hợp lệ');
    });

    test('cloze: dưới 2 / trên 6 lựa chọn', () {
      final f1 = _withExtras((g) => drill(g, 1)['options'] = ['a']);
      expectError(f1, '[0].mini_drills[1].options: cần 2–6 lựa chọn');
      final f2 = _withExtras((g) => drill(g, 1)['options'] = ['a', 'b', 'c', 'd', 'e', 'f', 'g']);
      expectError(f2, '[0].mini_drills[1].options: cần 2–6 lựa chọn');
    });

    test('cloze: lựa chọn trùng', () {
      final f = _withExtras((g) => drill(g, 1)['options'] = ['ように', 'ために', 'ように']);
      expectError(f, '[0].mini_drills[1].options[2]: lựa chọn "ように" bị trùng');
    });

    test('cloze: correct_index ngoài phạm vi (âm và quá lớn)', () {
      final f1 = _withExtras((g) => drill(g, 1)['correct_index'] = 3);
      expectError(f1, '[0].mini_drills[1].correct_index: correct_index 3 ngoài phạm vi 0..2');
      final f2 = _withExtras((g) => drill(g, 1)['correct_index'] = -1);
      expectError(f2, '[0].mini_drills[1].correct_index:');
    });

    test('cloze: ruby sai ở prompt_jp', () {
      final f = _withExtras((g) => drill(g, 1)['prompt_jp'] = '{写|しゃ（　）');
      expectError(f, '[0].mini_drills[1].prompt_jp: ruby không hợp lệ');
    });

    test('spot_error: error_index ngoài phạm vi', () {
      final f = _withExtras((g) => drill(g, 2)['error_index'] = 4);
      expectError(f, '[0].mini_drills[2].error_index: error_index 4 ngoài phạm vi 0..3');
    });

    test('spot_error: correction trùng mảnh sai (kể cả khác ruby)', () {
      final f = _withExtras((g) => drill(g, 2)['correction'] = '撮るも');
      expectError(f, '[0].mini_drills[2].correction: correction không được trùng');
    });

    test('thiếu explanation_vi', () {
      final f = _withExtras((g) => drill(g, 1).remove('explanation_vi'));
      expectError(f, '[0].mini_drills[1].explanation_vi: thiếu trường bắt buộc');
    });

    test('mini_drills không phải mảng → lỗi kiểu', () {
      final f = _withExtras((g) => g['mini_drills'] = 'x');
      expectError(f, '[0].mini_drills: phải là mảng');
    });
  });
}
