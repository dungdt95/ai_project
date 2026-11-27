import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

void main() {
  group('romajiToHiragana', () {
    const cases = <String, String>{
      'a': 'あ',
      'aiueo': 'あいうえお',
      'ka': 'か',
      'sushi': 'すし',
      'taberu': 'たべる',
      'nomu': 'のむ',
      'watashi': 'わたし',
      'gakusei': 'がくせい',
      'shi': 'し',
      'si': 'し',
      'chi': 'ち',
      'ti': 'ち',
      'tsu': 'つ',
      'tu': 'つ',
      'fu': 'ふ',
      'hu': 'ふ',
      'ji': 'じ',
      'zi': 'じ',
      'kya': 'きゃ',
      'kyo': 'きょ',
      'sha': 'しゃ',
      'sya': 'しゃ',
      'cha': 'ちゃ',
      'tya': 'ちゃ',
      'ja': 'じゃ',
      'jya': 'じゃ',
      'nya': 'にゃ',
      'ryo': 'りょ',
      'gakkou': 'がっこう',
      'kitte': 'きって',
      'zasshi': 'ざっし',
      'matcha': 'まっちゃ',
      'nippon': 'にっぽn',
      'kantan': 'かんたn',
      'hon': 'ほn',
      'honn': 'ほん',
      "hon'": 'ほん',
      'konnichiha': 'こんにちは',
      'onna': 'おんな',
      'kannai': 'かんない',
      "kan'ai": 'かんあい',
      'kannya': 'かんにゃ',
      'ra-men': 'らーめn',
      'wo': 'を',
      'ichi': 'いち',
      'xtu': 'っ',
      'xya': 'ゃ',
      'KA': 'か',
      'たべru': 'たべる',
      'ひらがな': 'ひらがな',
      'ka1': 'か1',
      'k': 'k',
      'sh': 'sh',
      '': '',
    };
    cases.forEach((input, expected) {
      test('"$input" → "$expected"', () => expect(romajiToHiragana(input), expected));
    });

    test('finalize: n cuối chuỗi thành ん', () {
      expect(romajiToHiragana('hon', finalize: true), 'ほん');
      expect(romajiToHiragana('nihon', finalize: true), 'にほん');
      expect(romajiToHiragana('n', finalize: true), 'ん');
    });

    test('đang gõ dở: không mất ký tự, gõ tiếp thì thành kana', () {
      var s = '';
      for (final ch in 'taberu'.split('')) {
        s = romajiToHiragana('$s$ch');
      }
      expect(s, 'たべる');
    });
  });

  group('normalizeKanaAnswer', () {
    test('katakana → hiragana, bỏ khoảng trắng, full-width ASCII', () {
      expect(normalizeKanaAnswer('パン'), 'ぱん');
      expect(normalizeKanaAnswer(' た べ る '), 'たべる');
      expect(normalizeKanaAnswer('ＴＡＢＥＲＵ'), 'taberu');
      expect(normalizeKanaAnswer('ラーメン'), 'らーめん');
      expect(normalizeKanaAnswer('か　き'), 'かき');
      expect(normalizeKanaAnswer(''), '');
    });
  });

  group('isKanaAnswerCorrect', () {
    test('đúng bằng hiragana/katakana/romaji', () {
      expect(isKanaAnswerCorrect('たべる', 'たべる'), isTrue);
      expect(isKanaAnswerCorrect('タベル', 'たべる'), isTrue);
      expect(isKanaAnswerCorrect('taberu', 'たべる'), isTrue);
      expect(isKanaAnswerCorrect(' ta beru ', 'たべる'), isTrue);
      expect(isKanaAnswerCorrect('pan', 'パン'), isTrue);
      expect(isKanaAnswerCorrect('nihon', 'にほん'), isTrue);
      expect(isKanaAnswerCorrect('ra-men', 'ラーメン'), isTrue);
      expect(isKanaAnswerCorrect('gakkou', 'がっこう'), isTrue);
    });

    test('sai hoặc rỗng', () {
      expect(isKanaAnswerCorrect('', 'たべる'), isFalse);
      expect(isKanaAnswerCorrect('tabeta', 'たべる'), isFalse);
      expect(isKanaAnswerCorrect('たべ', 'たべる'), isFalse);
      expect(isKanaAnswerCorrect('taberu', ''), isFalse);
      expect(isKanaAnswerCorrect('gakou', 'がっこう'), isFalse);
    });
  });
}
