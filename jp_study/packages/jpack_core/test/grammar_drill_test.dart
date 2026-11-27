import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

const _build = BuildDrill(
  chunks: ['ここで', '{写真|しゃしん}を', '{撮|と}っても', 'いいですか。'],
  vi: 'Chụp ảnh ở đây được không?',
  explanationVi: 'x',
);
const _cloze = ClozeDrill(
  promptJp: '（　）',
  hintVi: null,
  options: ['ように', 'ために', 'とおりに', 'のに'],
  correctIndex: 1,
  explanationVi: 'x',
);
const _spot = SpotErrorDrill(
  sentenceChunks: ['{日本語|にほんご}が', '{話|はな}せる', 'ために', '{練習|れんしゅう}します。'],
  errorIndex: 2,
  correction: 'ように',
  explanationVi: 'x',
);
const _extras = GrammarExtras(miniDrills: [_build, _cloze, _spot]);

void main() {
  group('scoreDrill', () {
    test('build: đúng thứ tự gốc', () {
      expect(scoreDrill(_build, BuildAnswer(List.of(_build.chunks))), isTrue);
    });

    test('build: sai thứ tự, thiếu mảnh, thừa mảnh', () {
      expect(scoreDrill(_build, BuildAnswer([..._build.chunks.reversed])), isFalse);
      expect(scoreDrill(_build, BuildAnswer(_build.chunks.take(3).toList())), isFalse);
      expect(scoreDrill(_build, BuildAnswer([..._build.chunks, 'x'])), isFalse);
      expect(scoreDrill(_build, const BuildAnswer([])), isFalse);
    });

    test('build: hai mảnh trùng chữ đổi chỗ vẫn đúng', () {
      const d = BuildDrill(chunks: ['は', '私', 'は', 'です'], vi: 'x', explanationVi: 'x');
      expect(scoreDrill(d, const BuildAnswer(['は', '私', 'は', 'です'])), isTrue);
    });

    test('cloze: đúng / sai / ngoài phạm vi', () {
      expect(scoreDrill(_cloze, const ClozeAnswer(1)), isTrue);
      expect(scoreDrill(_cloze, const ClozeAnswer(0)), isFalse);
      expect(scoreDrill(_cloze, const ClozeAnswer(-1)), isFalse);
      expect(scoreDrill(_cloze, const ClozeAnswer(9)), isFalse);
    });

    test('spot_error: phải đúng cả mảnh lẫn cách sửa', () {
      expect(scoreDrill(_spot, const SpotErrorAnswer(2, 'ように')), isTrue);
      expect(scoreDrill(_spot, const SpotErrorAnswer(2, 'ために')), isFalse);
      expect(scoreDrill(_spot, const SpotErrorAnswer(1, 'ように')), isFalse);
      expect(scoreDrill(_spot, const SpotErrorAnswer(2, null)), isFalse);
    });

    test('sai kiểu câu trả lời → sai', () {
      expect(scoreDrill(_cloze, const BuildAnswer(['a'])), isFalse);
      expect(scoreDrill(_build, const ClozeAnswer(0)), isFalse);
      expect(scoreDrill(_spot, const ClozeAnswer(2)), isFalse);
    });
  });

  group('drill uid', () {
    test('khứ hồi', () {
      expect(drillUid('n5s_g_0009', 2), 'drill:n5s_g_0009:2');
      expect(parseDrillUid('drill:n5s_g_0009:2'), (grammarUid: 'n5s_g_0009', index: 2));
    });

    test('dạng sai → null', () {
      for (final bad in [
        'drill:x',
        'conj:v:te',
        'drill::1',
        'drill:g:-1',
        'drill:g:a',
        'drill:G:1',
        'drill:g:1:2',
        '',
      ]) {
        expect(parseDrillUid(bad), isNull, reason: bad);
      }
    });
  });

  group('buildDisplayOrder', () {
    test('là hoán vị, tất định, khác thứ tự gốc', () {
      final a = buildDisplayOrder(_build, 'drill:g:0');
      expect(a.toList()..sort(), [0, 1, 2, 3]);
      expect(buildDisplayOrder(_build, 'drill:g:0'), a);
      expect(a, isNot([0, 1, 2, 3]));
    });

    test('mọi seed đều không trả đúng thứ tự gốc', () {
      for (var i = 0; i < 200; i++) {
        expect(buildDisplayOrder(_build, 'k$i'), isNot([0, 1, 2, 3]));
      }
    });

    test('mọi mảnh giống nhau → trả thứ tự bất kỳ không lỗi', () {
      const d = BuildDrill(chunks: ['a', 'a', 'a'], vi: 'x', explanationVi: 'x');
      expect(buildDisplayOrder(d, 's').toList()..sort(), [0, 1, 2]);
    });
  });

  group('spotErrorOptions', () {
    test('chứa đúng 1 correction, không trùng, tối đa 4, tất định', () {
      final o = spotErrorOptions(_spot, _extras, 'drill:g:2');
      expect(o.where((e) => e == 'ように'), hasLength(1));
      expect(o.toSet(), hasLength(o.length));
      expect(o.length, inInclusiveRange(2, 4));
      expect(spotErrorOptions(_spot, _extras, 'drill:g:2'), o);
    });

    test('nhiễu lấy từ lựa chọn cloze của cùng mẫu', () {
      final o = spotErrorOptions(_spot, _extras, 'drill:g:2');
      expect(o.toSet().difference({'ように', 'ために', 'とおりに', 'のに'}), isEmpty);
      expect(o, hasLength(4));
    });

    test('không có drill khác → nhiễu từ mảnh ngắn của chính câu, bù bằng mảnh sai; luôn ≥ 2 lựa chọn', () {
      final o = spotErrorOptions(_spot, const GrammarExtras(miniDrills: [_spot]), 's');
      expect(o, contains('ように'));
      expect(o.length, inInclusiveRange(2, 4));
      expect(o.any((e) => e.contains('。')), isFalse);
      const tiny = SpotErrorDrill(sentenceChunks: ['a', 'b', 'c'], errorIndex: 1, correction: 'x', explanationVi: 'x');
      expect(spotErrorOptions(tiny, const GrammarExtras(miniDrills: [tiny]), 's').toSet(), {'x', 'a', 'c', 'b'});
    });

    test('không chọn câu dài (có 。) làm nhiễu', () {
      final o = spotErrorOptions(_spot, _extras, 's');
      expect(o.any((e) => e.contains('。')), isFalse);
    });
  });

  group('highlight ưu tiên hơn heuristic', () {
    const jp = '{私|わたし}は{学生|がくせい}です。';

    test('makeGrammarCloze dùng highlight khi có', () {
      final r = makeGrammarCloze(jp, pattern: '～は～です', highlight: '学生')!;
      expect(r.answerText, '学生');
      expect(r.full, jp);
    });

    test('highlight cắt ngang ruby → lấy cả khối ruby', () {
      final r = makeGrammarCloze(jp, pattern: '～は～です', highlight: '生で')!;
      expect(r.answerText, '学生で');
      expect(r.before, '{私|わたし}は');
    });

    test('highlight không có trong câu → lùi về heuristic', () {
      expect(makeGrammarCloze(jp, pattern: '～は～です', highlight: 'ですか'), makeGrammarCloze(jp, pattern: '～は～です'));
    });

    test('highlight rỗng/null → heuristic cũ', () {
      expect(makeGrammarCloze(jp, pattern: '～は～です', highlight: ''), makeGrammarCloze(jp, pattern: '～は～です'));
    });

    test('grammarHighlightRange theo highlight', () {
      final r = grammarHighlightRange(jp, pattern: '～は～です', highlight: 'は学生です')!;
      expect(stripRuby(jp).substring(r.start, r.end), 'は学生です');
    });
  });
}
