import 'dart:convert';
import 'dart:io';

import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

String _cut(String rubyJp, HighlightRange r) => stripRuby(rubyJp).substring(r.start, r.end);

void main() {
  group('grammarHighlightRange', () {
    test('khoảng trên chuỗi đã bỏ ruby', () {
      const jp = '{飲|の}みませんか。';
      final r = grammarHighlightRange(jp, pattern: '～ませんか')!;
      expect(r, (start: 2, end: 6));
      expect(_cut(jp, r), 'ませんか');
    });

    test('て → で (động từ nhóm I)', () {
      const jp = '{水|みず}を{飲|の}んでください。';
      final r = grammarHighlightRange(jp, pattern: '～てください')!;
      expect(_cut(jp, r), 'でください');
    });

    test('không khớp / ruby sai / pattern rỗng → null', () {
      expect(grammarHighlightRange('これは{本|ほん}です。', pattern: '～てください'), isNull);
      expect(grammarHighlightRange('{これ は', pattern: '～です'), isNull);
      expect(grammarHighlightRange('これは本です。', pattern: '～'), isNull);
      expect(grammarHighlightRange('', pattern: '～です'), isNull);
    });

    test('mảnh nằm giữa chữ có ruby không được tô riêng', () {
      expect(grammarHighlightRange('{日曜日|にちようび}です。', pattern: '日'), isNull);
    });
  });

  group('snapRangeToRuby', () {
    const jp = 'あ{日曜日|にちようび}い'; // plain: あ日曜日い (0..5)

    test('khoảng không đụng ruby giữ nguyên', () {
      expect(snapRangeToRuby(jp, 0, 1), (start: 0, end: 1));
      expect(snapRangeToRuby(jp, 4, 5), (start: 4, end: 5));
    });

    test('cắt ngang khối ruby → lấy cả khối', () {
      expect(snapRangeToRuby(jp, 2, 3), (start: 1, end: 4));
      expect(snapRangeToRuby(jp, 0, 2), (start: 0, end: 4));
      expect(snapRangeToRuby(jp, 3, 5), (start: 1, end: 5));
      expect(snapRangeToRuby(jp, 0, 5), (start: 0, end: 5));
    });

    test('ca biên: rỗng, ngược, ngoài phạm vi, ruby sai', () {
      expect(snapRangeToRuby(jp, 2, 2), isNull);
      expect(snapRangeToRuby(jp, 3, 1), isNull);
      expect(snapRangeToRuby(jp, 9, 12), isNull);
      expect(snapRangeToRuby(jp, -3, 2), (start: 0, end: 4));
      expect(snapRangeToRuby(jp, 0, 99), (start: 0, end: 5));
      expect(snapRangeToRuby('{日|に', 0, 1), isNull);
    });
  });

  test('20 ví dụ của 10 mẫu gói mẫu: bảng cụm được tô', () {
    final file = File('../../sample_packs/n5_sample/data/grammar.json');
    final list = (jsonDecode(file.readAsStringSync()) as List).cast<Map<String, Object?>>();
    final got = <String, String?>{};
    for (final g in list) {
      final examples = (g['examples']! as List).cast<Map<String, Object?>>();
      for (var i = 0; i < examples.length; i++) {
        final jp = examples[i]['jp']! as String;
        final r = grammarHighlightRange(jp, pattern: g['pattern']! as String);
        got['${g['uid']}#${i + 1}'] = r == null ? null : _cut(jp, r);
        if (r != null) {
          // Sau khi khớp ranh giới ruby thì khoảng không đổi (heuristic đã bám ranh giới atom).
          expect(snapRangeToRuby(jp, r.start, r.end), r, reason: '${g['uid']}#${i + 1}');
        }
      }
    }
    expect(got, hasLength(20));
    expect(got, <String, String?>{
      'n5s_g_0001#1': 'です',
      'n5s_g_0001#2': 'です',
      'n5s_g_0002#1': 'ではありません',
      'n5s_g_0002#2': 'ではありません',
      'n5s_g_0003#1': 'の',
      'n5s_g_0003#2': 'の',
      'n5s_g_0004#1': 'ます',
      'n5s_g_0004#2': 'ます',
      'n5s_g_0005#1': '行きます',
      'n5s_g_0005#2': 'へ',
      'n5s_g_0006#1': 'で',
      'n5s_g_0006#2': 'で',
      'n5s_g_0007#1': 'ませんか',
      'n5s_g_0007#2': 'ませんか',
      'n5s_g_0008#1': 'てください',
      'n5s_g_0008#2': 'でください',
      'n5s_g_0009#1': 'てもいいです',
      'n5s_g_0009#2': 'でもいいです',
      'n5s_g_0010#1': 'から',
      'n5s_g_0010#2': 'から',
    });
  });
}
