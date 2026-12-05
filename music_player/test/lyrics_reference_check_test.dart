import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/lyrics/domain/lrc_parser.dart';
import 'package:music_player/features/lyrics/domain/lyrics_reference_check.dart';

LyricLine l(String t, [int? sec]) =>
    LyricLine(text: t, time: sec == null ? null : Duration(seconds: sec));

void main() {
  group('matchReferenceLines', () {
    test('khớp theo thứ tự, bỏ qua dấu/hoa thường', () {
      final m = matchReferenceLines(
        [l('em oi anh yeu em'), l('Mai ben nhau')],
        ['Em ơi anh yêu em', 'Mãi bên nhau'],
      );
      expect(m, [0, 1]);
    });

    test('điệp khúc hát nhiều lần: một câu LRC khớp nhiều câu lời, giữ thứ tự', () {
      final m = matchReferenceLines(
        [l('Anh yêu em mãi mãi'), l('Trời mưa rơi'), l('Anh yêu em mãi mãi')],
        ['Anh yêu em mãi mãi', 'Trời mưa rơi'],
      );
      expect(m, [0, 1, 0]);
    });

    test('hai câu LRC giống nhau: ưu tiên câu ngay sau câu khớp trước', () {
      final m = matchReferenceLines(
        [l('la la anh yêu em'), l('la la anh yêu em')],
        ['la la anh yêu em', 'la la anh yêu em'],
      );
      expect(m, [0, 1]);
    });

    test('câu không khớp (< 0.6) trả null', () {
      final m = matchReferenceLines(
        [l('Hoàn toàn khác biệt nhau'), l('anh yêu em')],
        ['Trời mưa rơi trên phố', 'em yêu anh'],
      );
      expect(m, [null, null]); // "anh yêu em" vs "em yêu anh" chỉ khớp 1/3
    });

    test('một câu lời gộp hai câu LRC', () {
      final spans = matchReferenceSpans(
        [l('Trời mưa rơi trên phố vắng người')],
        ['Trời mưa rơi', 'Trên phố vắng người'],
      );
      expect(spans.single!.start, 0);
      expect(spans.single!.span, 2);
      expect(spans.single!.partial, isFalse);
    });

    test('một câu LRC bị tách thành hai câu lời: cả hai cùng khớp, đánh dấu partial', () {
      final spans = matchReferenceSpans(
        [l('Trời mưa rơi trên phố', 10), l('vắng người qua lại', 14), l('Câu khác nữa', 18)],
        ['Trời mưa rơi trên phố vắng người qua lại', 'Câu khác nữa'],
      );
      expect(spans[0]!.start, 0);
      expect(spans[0]!.partial, isTrue);
      expect(spans[1]!.start, 0);
      expect(spans[1]!.partial, isTrue);
      expect(spans[2]!.start, 1);
      expect(spans[2]!.partial, isFalse);
    });
  });

  group('fillMissingWords', () {
    test('"mãi" vs "mãi mãi" -> "mãi mãi"', () {
      final r = fillMissingWords('mãi', 'mãi mãi');
      expect(r.text, 'mãi mãi');
      expect(r.added, ['mãi']);
    });

    test('thiếu từ ở giữa, giữ chính tả LRC cho từ chèn', () {
      final r = fillMissingWords('anh yêu nhau', 'anh yêu em thật nhiều nhau');
      // lời 3 từ, LRC 6 từ: độ khớp 3/6 = 0.5 -> không đụng
      expect(r.text, 'anh yêu nhau');
      final r2 = fillMissingWords('anh yêu nhau mãi', 'anh yêu thật nhau mãi');
      expect(r2.text, 'anh yêu thật nhau mãi');
      expect(r2.added, ['thật']);
      expect(r2.addedIndexes, [2]);
    });

    test('thiếu 1-3 từ ở cuối và đầu, giữ dấu câu và chữ hoa đầu câu', () {
      final end = fillMissingWords('Anh yêu em,', 'Anh yêu em thật nhiều');
      expect(end.text, 'Anh yêu em thật nhiều,');
      expect(end.added, ['thật', 'nhiều']);
      final start = fillMissingWords('Yêu em mãi mãi', 'Anh yêu em mãi mãi');
      expect(start.text, 'Anh yêu em mãi mãi');
    });

    test('đại từ khác: "anh yêu em" vs "em yêu anh" KHÔNG đổi', () {
      expect(fillMissingWords('anh yêu em', 'em yêu anh').text, 'anh yêu em');
      expect(fillMissingWords('anh yêu em nhiều lắm', 'em yêu anh nhiều lắm').text,
          'anh yêu em nhiều lắm');
    });

    test('câu có từ không có trong LRC (thay từ) không bị chèn', () {
      expect(fillMissingWords('anh nhớ em lắm', 'anh yêu em thật lắm').text,
          'anh nhớ em lắm');
    });

    test('câu lệch < 0.6 không đụng', () {
      expect(fillMissingWords('trời mưa', 'chiều nay trời mưa rơi buồn lắm').text,
          'trời mưa');
      expect(fillMissingWords('hoàn toàn khác', 'chẳng liên quan gì cả').text,
          'hoàn toàn khác');
    });

    test('ca sĩ bỏ từ đệm "ơi" vẫn được chèn lại (hệ quả đã biết của quy tắc deletion)', () {
      expect(fillMissingWords('anh yêu em', 'anh yêu em ơi').text, 'anh yêu em ơi');
    });

    test('quá 3 từ thiếu trong một khoảng thì không chèn', () {
      expect(fillMissingWords('a b c d e', 'a b c d e f g h i').text, 'a b c d e');
    });

    test('interiorOnly: chỉ chèn giữa các từ đã khớp, không chèn đầu/cuối', () {
      final edge = fillMissingWords('em yêu anh', 'ơi em yêu anh nhiều', interiorOnly: true);
      expect(edge.text, 'em yêu anh');
      final mid = fillMissingWords('em yêu nhiều', 'ơi em yêu anh nhiều', interiorOnly: true);
      expect(mid.text, 'em yêu anh nhiều');
      expect(mid.added, ['anh']);
    });
  });

  group('findMissingLines', () {
    test('câu LRC giữa hai câu lời khớp liên tiếp được báo kèm khoảng thời gian, không chèn', () {
      final lines = [l('Câu một ở đây', 10), l('Câu bốn ở đây', 30)];
      final refs = ['Câu một ở đây', 'Câu hai ở giữa', 'Câu ba ở giữa', 'Câu bốn ở đây'];
      final matches = matchReferenceSpans(lines, refs);
      final missing = findMissingLines(lines, matches, refs);
      expect(missing.map((m) => m.refIndex), [1, 2]);
      expect(missing.first.afterLineIndex, 0);
      expect(missing.first.from, const Duration(seconds: 10));
      expect(missing.first.to, const Duration(seconds: 30));
    });

    test('không báo khi câu LRC đã được khớp ở chỗ khác hoặc hai câu liền nhau', () {
      final lines = [l('Câu một ở đây'), l('Câu hai ở giữa'), l('Câu một ở đây')];
      final refs = ['Câu một ở đây', 'Câu hai ở giữa'];
      final matches = matchReferenceSpans(lines, refs);
      expect(findMissingLines(lines, matches, refs), isEmpty);
    });
  });

  group('referenceCheck', () {
    test('bổ sung từ, giữ số dòng và mốc; báo câu thiếu/không tìm thấy', () {
      final lines = [l('Anh yêu em mãi', 10), l('Trời mưa rơi trên phố', 20), l('Kết thúc bài hát', 40)];
      final refs = [
        'Anh yêu em mãi mãi',
        'Trời mưa rơi trên phố',
        'Câu bị bỏ qua hoàn toàn',
        'Kết thúc bài hát',
        'Đoạn thừa không hát',
      ];
      final r = referenceCheck(lines, refs);
      expect(r.lines.map((e) => e.text),
          ['Anh yêu em mãi mãi', 'Trời mưa rơi trên phố', 'Kết thúc bài hát']);
      expect(r.lines.map((e) => e.time), lines.map((e) => e.time));
      expect(r.addedWordCount, 1);
      expect(r.additions.single.lineIndex, 0);
      expect(r.missing.map((m) => m.text), ['Câu bị bỏ qua hoàn toàn']);
      expect(r.unmatchedRefLines, ['Đoạn thừa không hát']);
    });

    test('câu LRC bị tách hai dòng: không chèn phần của dòng kề vào đầu/cuối', () {
      final lines = [l('Trời mưa rơi trên phố', 10), l('vắng người qua lại', 14)];
      final refs = ['Trời mưa rơi trên phố vắng người qua lại'];
      final r = referenceCheck(lines, refs);
      expect(r.lines.map((e) => e.text), ['Trời mưa rơi trên phố', 'vắng người qua lại']);
      expect(r.additions, isEmpty);
    });

    test('câu LRC tách hai dòng: thiếu từ ở giữa một dòng vẫn được bổ sung', () {
      final lines = [l('Trời mưa rơi phố', 10), l('vắng người qua lại', 14)];
      final refs = ['Trời mưa rơi trên phố vắng người qua lại'];
      final r = referenceCheck(lines, refs);
      expect(r.lines.first.text, 'Trời mưa rơi trên phố');
      expect(r.lines.last.text, 'vắng người qua lại');
    });

    test('lời cover thay đại từ: không đổi gì', () {
      final lines = [l('Anh yêu em nhiều lắm', 10)];
      final r = referenceCheck(lines, ['Em yêu anh nhiều lắm']);
      expect(r.lines.single.text, 'Anh yêu em nhiều lắm');
      expect(r.additions, isEmpty);
    });
  });
}
