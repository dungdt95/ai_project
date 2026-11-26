import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

void main() {
  test('parse {毎朝|まいあさ}パン', () {
    expect(parseRuby('{毎朝|まいあさ}パンを{食|た}べます。'), [
      const RubySegment('毎朝', 'まいあさ'),
      const RubySegment('パンを'),
      const RubySegment('食', 'た'),
      const RubySegment('べます。'),
    ]);
  });

  test('chuỗi không ruby → 1 segment thường', () {
    final s = parseRuby('こんにちは');
    expect(s, [const RubySegment('こんにちは')]);
    expect(s.single.hasRuby, isFalse);
    expect(parseRuby(''), isEmpty);
  });

  test('stripRuby và toKana', () {
    const s = '{毎朝|まいあさ}パンを{食|た}べます。';
    expect(stripRuby(s), '毎朝パンを食べます。');
    expect(toKana(s), 'まいあさパンをたべます。');
    expect(stripRuby('ただの文'), 'ただの文');
  });

  test('ruby katakana và ー hợp lệ', () {
    expect(toKana('{駅|エキ}と{先輩|せんぱい}と{朝|あさー}'), 'エキとせんぱいとあさー');
  });

  test('ngoặc lỗi → RubyFormatException', () {
    for (final bad in [
      '{食|た',
      '食|た}',
      '{食た}',
      '{|た}',
      '{食|}',
      '{{食|た}}',
      '{食|た|べ}',
      '{食|食}',
      '{食|ta}',
      '{食|た}}',
    ]) {
      expect(() => parseRuby(bad), throwsA(isA<RubyFormatException>()), reason: bad);
      expect(tryParseRuby(bad), isNull, reason: bad);
      expect(() => stripRuby(bad), throwsA(isA<RubyFormatException>()), reason: bad);
    }
  });

  test('isKanaOnly', () {
    expect(isKanaOnly('たべる'), isTrue);
    expect(isKanaOnly('パーティー'), isTrue);
    expect(isKanaOnly('食べる'), isFalse);
    expect(isKanaOnly(''), isFalse);
  });
}
