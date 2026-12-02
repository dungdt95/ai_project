import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

void main() {
  group('parseRubyLenient', () {
    test('chuỗi hợp lệ cho kết quả giống parseRuby', () {
      const s = '{毎朝|まいあさ}パンを{食|た}べます。';
      expect(parseRubyLenient(s), parseRuby(s));
    });

    test('rỗng và không ruby', () {
      expect(parseRubyLenient(''), isEmpty);
      expect(parseRubyLenient('こんにちは'), [const RubySegment('こんにちは')]);
    });

    test('thiếu } đóng: giữ nguyên như chữ thường, không ném lỗi', () {
      expect(parseRubyLenient('{漢字|かんじ'), [const RubySegment('{漢字|かんじ')]);
      expect(() => parseRuby('{漢字|かんじ'), throwsA(isA<RubyFormatException>()));
    });

    test('} lẻ và { lồng nhau: phần hợp lệ vẫn thành ruby', () {
      expect(parseRubyLenient('a}b'), [const RubySegment('a}b')]);
      expect(parseRubyLenient('x{y{漢|かん}z'), [
        const RubySegment('x{y'),
        const RubySegment('漢', 'かん'),
        const RubySegment('z'),
      ]);
    });

    test('thiếu |, nhiều |, gốc rỗng, đọc không phải kana: khối đó là chữ thường', () {
      expect(parseRubyLenient('{漢字}'), [const RubySegment('{漢字}')]);
      expect(parseRubyLenient('{a|b|c}'), [const RubySegment('{a|b|c}')]);
      expect(parseRubyLenient('{|かな}'), [const RubySegment('{|かな}')]);
      expect(parseRubyLenient('{漢字|kanji}'), [const RubySegment('{漢字|kanji}')]);
      expect(parseRubyLenient('{漢字|}'), [const RubySegment('{漢字|}')]);
    });

    test('lẫn khối đúng và sai trong cùng chuỗi', () {
      expect(parseRubyLenient('{私|わたし}は{学生|gakusei}です{'), [
        const RubySegment('私', 'わたし'),
        const RubySegment('は{学生|gakusei}です{'),
      ]);
    });

    test('đoạn chữ thường liền nhau được gộp', () {
      final segs = parseRubyLenient('a{b}c}d');
      expect(segs, [const RubySegment('a{b}c}d')]);
    });

    test('mọi đầu vào ngẫu nhiên đều không ném lỗi và bảo toàn chữ khi ghép lại', () {
      const alphabet = ['{', '}', '|', '漢', 'か', 'a', ' ', 'ー'];
      var seed = 7;
      int next() => seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      for (var n = 0; n < 500; n++) {
        final b = StringBuffer();
        for (var k = 0; k < 1 + next() % 14; k++) {
          b.write(alphabet[next() % alphabet.length]);
        }
        final s = b.toString();
        final segs = parseRubyLenient(s);
        // Ghép lại bằng toString() (ruby dạng {gốc|đọc}) phải ra đúng chuỗi ban đầu.
        expect(segs.join(), s, reason: 'input: $s');
      }
    });
  });

  test('stripRubyLenient bỏ ruby hợp lệ, giữ ngoặc lỗi', () {
    expect(stripRubyLenient('{毎朝|まいあさ}パン{'), '毎朝パン{');
    expect(stripRubyLenient(''), '');
  });
}
