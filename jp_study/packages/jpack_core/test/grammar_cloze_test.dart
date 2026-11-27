import 'dart:convert';
import 'dart:io';

import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

void main() {
  test('tách mảnh pattern', () {
    expect(grammarPatternFragments('～は～です'), ['です', 'は']);
    expect(grammarPatternFragments('～へ／に 行きます'), ['行きます', 'へ', 'に']);
    expect(grammarPatternFragments('N1 は N2 です'), ['です', 'は']);
    expect(grammarPatternFragments('～てください'), ['てください']);
    expect(grammarPatternFragments('～'), isEmpty);
    expect(grammarPatternFragments(''), isEmpty);
  });

  test('che mảnh dài nhất, giữ ruby phần còn lại', () {
    final r = makeGrammarCloze('{飲|の}みませんか。', pattern: '～ませんか')!;
    expect((r.before, r.answer, r.after), ('{飲|の}み', 'ませんか', '。'));
  });

  test('て → で khi động từ nhóm I', () {
    final r = makeGrammarCloze('{水|みず}を{飲|の}んでください。', pattern: '～てください')!;
    expect(r.answerText, 'でください');
  });

  test('không khớp / ruby sai → null', () {
    expect(makeGrammarCloze('これは{本|ほん}です。', pattern: '～てください'), isNull);
    expect(makeGrammarCloze('{これ は', pattern: '～です'), isNull);
    expect(makeGrammarCloze('これは本です。', pattern: '～'), isNull);
  });

  test('ranh giới ruby: mảnh nằm giữa chữ có ruby không bị cắt', () {
    // 日 nằm trong {日曜日|…} nên không được che riêng.
    expect(makeGrammarCloze('{日曜日|にちようび}です。', pattern: '日'), isNull);
  });

  test('10 mẫu của gói mẫu: bảng khớp', () {
    final file = File('../../sample_packs/n5_sample/data/grammar.json');
    final list = (jsonDecode(file.readAsStringSync()) as List).cast<Map<String, Object?>>();
    expect(list, hasLength(10));
    final rows = <String>[];
    var matchedGrammars = 0;
    for (final g in list) {
      final examples = (g['examples']! as List).cast<Map<String, Object?>>();
      final shown = <String>[];
      var anyHit = false;
      for (var i = 0; i < examples.length; i++) {
        final r = makeGrammarCloze(examples[i]['jp']! as String, pattern: g['pattern']! as String);
        shown.add(r == null ? 'ví dụ ${i + 1}: KHÔNG' : 'ví dụ ${i + 1}: "${r.answerText}"');
        if (r != null) anyHit = true;
      }
      if (anyHit) matchedGrammars++;
      rows.add('${g['uid']} ${g['pattern']} → ${shown.join(' | ')}');
    }
    // ignore: avoid_print
    print(rows.join('\n'));
    expect(matchedGrammars, 10, reason: 'Mỗi mẫu phải có ít nhất 1 ví dụ che được:\n${rows.join('\n')}');
  });
}
