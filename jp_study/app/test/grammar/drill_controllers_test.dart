import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/data/grammar/compare_table.dart';
import 'package:jpstudy/data/grammar/drill_controllers.dart';
import 'package:jpstudy/data/grammar/grammar_drill_ref.dart';

const _build = BuildDrill(chunks: ['ここで', '{写真|しゃしん}を', '{撮|と}っても', 'いいですか。'], vi: 'x', explanationVi: 'x');
const _cloze = ClozeDrill(promptJp: '（　）', hintVi: null, options: ['を', 'は', 'へ'], correctIndex: 1, explanationVi: 'x');
const _spot = SpotErrorDrill(
  sentenceChunks: ['{私|わたし}', 'を', '{学生|がくせい}', 'です。'],
  errorIndex: 1,
  correction: 'は',
  explanationVi: 'x',
);
const _extras = GrammarExtras(miniDrills: [_build, _cloze, _spot]);

void main() {
  group('BuildDrillController', () {
    test('hiển thị trộn, khác thứ tự gốc, tất định theo uid', () {
      final a = BuildDrillController(_build, 'drill:g:0');
      expect(a.displayOrder, isNot([0, 1, 2, 3]));
      expect(BuildDrillController(_build, 'drill:g:0').displayOrder, a.displayOrder);
    });

    test('xếp đúng thứ tự → đúng; sau khi chấm khoá', () {
      final c = BuildDrillController(_build, 's');
      expect(c.check(), isNull, reason: 'chưa đủ mảnh');
      for (final i in [0, 1, 2, 3]) {
        expect(c.place(i), isTrue);
      }
      expect(c.isFull, isTrue);
      expect(c.check(), isTrue);
      expect(c.place(0), isFalse);
      expect(c.removeAt(0), isFalse);
      expect(c.fullSentence, 'ここで写真を撮ってもいいですか。');
    });

    test('xếp sai thứ tự → sai', () {
      final c = BuildDrillController(_build, 's');
      for (final i in [1, 0, 2, 3]) {
        c.place(i);
      }
      expect(c.check(), isFalse);
    });

    test('gỡ mảnh / xoá hết / không đặt trùng / ngoài phạm vi', () {
      final c = BuildDrillController(_build, 's');
      expect(c.place(2), isTrue);
      expect(c.place(2), isFalse);
      expect(c.place(9), isFalse);
      expect(c.place(-1), isFalse);
      expect(c.place(0), isTrue);
      expect(c.removeAt(0), isTrue);
      expect(c.placed, [0]);
      expect(c.removeAt(5), isFalse);
      c.clear();
      expect(c.placed, isEmpty);
    });
  });

  group('ClozeDrillController', () {
    test('chọn đúng / sai, khoá sau khi chọn', () {
      final ok = ClozeDrillController(_cloze);
      expect(ok.select(1), isTrue);
      expect(ok.isCorrect, isTrue);
      expect(ok.select(0), isFalse);
      final bad = ClozeDrillController(_cloze)..select(2);
      expect(bad.isCorrect, isFalse);
      expect(ClozeDrillController(_cloze).select(7), isFalse);
    });
  });

  group('SpotErrorController', () {
    GrammarDrillRef ref() => GrammarDrillRef(grammarUid: 'g', index: 2, extras: _extras);

    test('đúng mảnh + đúng cách sửa → đúng', () {
      final c = SpotErrorController(ref());
      expect(c.pickFix(0), isFalse, reason: 'chưa chọn mảnh');
      expect(c.pickChunk(1), isTrue);
      expect(c.options, contains('は'));
      expect(c.options.length, inInclusiveRange(2, 4));
      expect(c.pickFix(c.options.indexOf('は')), isTrue);
      expect(c.result, isTrue);
      expect(c.correctedSentence, '私は学生です。');
      expect(c.pickChunk(0), isFalse, reason: 'đã chấm');
    });

    test('chọn nhầm mảnh → sai dù cách sửa đúng', () {
      final c = SpotErrorController(ref())..pickChunk(0);
      c.pickFix(c.options.indexOf('は'));
      expect(c.result, isFalse);
    });

    test('đúng mảnh nhưng sửa sai → sai', () {
      final c = SpotErrorController(ref())..pickChunk(1);
      c.pickFix(c.options.indexWhere((o) => o != 'は'));
      expect(c.result, isFalse);
    });

    test('đổi mảnh được trước khi chọn cách sửa; options tất định theo uid', () {
      final c = SpotErrorController(ref())..pickChunk(0);
      expect(c.pickChunk(1), isTrue);
      expect(c.chunk, 1);
      expect(SpotErrorController(ref()).options, c.options);
    });
  });

  group('GrammarDrillRef', () {
    test('tryCreate: chỉ số hợp lệ', () {
      final r = GrammarDrillRef.tryCreate('g', 1, _extras)!;
      expect(r.uid, 'drill:g:1');
      expect(r.drill.type, 'cloze');
      expect(r.linkedUids, ['g']);
    });

    test('chỉ số ngoài phạm vi / không có extras → null', () {
      expect(GrammarDrillRef.tryCreate('g', 3, _extras), isNull);
      expect(GrammarDrillRef.tryCreate('g', -1, _extras), isNull);
      expect(GrammarDrillRef.tryCreate('g', 0, null), isNull);
    });

    test('allOf theo thứ tự trong gói; không extras → rỗng', () {
      expect(GrammarDrillRef.allOf('g', _extras).map((e) => e.drill.type), ['build', 'cloze', 'spot_error']);
      expect(GrammarDrillRef.allOf('g', null), isEmpty);
    });
  });

  group('parseCompareTable', () {
    test('bảng có hàng tiêu đề, có/không có | ở hai đầu, bỏ dòng phân cách', () {
      expect(parseCompareTable('A | B\nx | y\nz | w'), [
        ['A', 'B'],
        ['x', 'y'],
        ['z', 'w'],
      ]);
      expect(parseCompareTable('| A | B |\n|---|---|\n| x | y |'), [
        ['A', 'B'],
        ['x', 'y'],
      ]);
    });

    test('không phải bảng → null', () {
      expect(parseCompareTable(null), isNull);
      expect(parseCompareTable(''), isNull);
      expect(parseCompareTable('Chỉ một dòng | hai ô'), isNull);
      expect(parseCompareTable('Văn xuôi bình thường.\nDòng hai không có gạch.'), isNull);
      expect(parseCompareTable('A | B\nx | y | z'), isNull, reason: 'số ô lệch');
      expect(parseCompareTable('A | B\nx | '), isNull, reason: 'ô rỗng');
    });
  });
}
