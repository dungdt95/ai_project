import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/lyrics/domain/lrc_parser.dart';
import 'package:music_player/features/lyrics/domain/lyrics_proofread_guard.dart';

void main() {
  group('guardProofreadLine', () {
    test('khôi phục đại từ bị đổi chỗ (anh/em)', () {
      final g = guardProofreadLine('anh yêu em', 'em yêu anh');
      expect(g.text, 'anh yêu em');
      expect(g.reverted, isFalse);
      expect(g.restoredWords, 2);
    });

    test('đại từ hoán vị kèm sửa dấu: giữ đại từ nghe, giữ dấu đã sửa', () {
      // "nguoi" (nghe) vs "người" (sửa) cùng gốc → không khôi phục cách viết thiếu dấu.
      final g = guardProofreadLine('nguoi oi anh nho em', 'người ơi em nhớ anh');
      expect(g.text, 'người ơi anh nhớ em');
      expect(g.restoredWords, 2);
    });

    test('sửa dấu được giữ nguyên', () {
      final g = guardProofreadLine('toi yeu em', 'tôi yêu em');
      expect(g.text, 'tôi yêu em');
      expect(g.restoredWords, 0);
      expect(g.reverted, isFalse);
    });

    test('đại từ thay mà vẫn sửa dấu từ khác', () {
      final g = guardProofreadLine('anh nho nguoi', 'em nhớ người');
      expect(g.text, 'anh nhớ người');
      expect(g.restoredWords, 1);
    });

    test('câu hoàn toàn khác bị revert', () {
      final g = guardProofreadLine('trời hôm nay đẹp quá', 'ngày mai mưa rơi mãi');
      expect(g.reverted, isTrue);
      expect(g.text, 'trời hôm nay đẹp quá');
    });

    test('chữ hoa đầu câu được giữ khi khôi phục đại từ', () {
      final g = guardProofreadLine('anh nhớ em', 'Em nhớ anh');
      expect(g.text, 'Anh nhớ em');
    });

    test('dấu câu của bản sửa được giữ', () {
      final g = guardProofreadLine('anh ơi', 'Em ơi,');
      expect(g.text, 'Anh ơi,');
    });

    test('câu sửa rỗng giữ câu nghe', () {
      final g = guardProofreadLine('abc', '  ');
      expect(g.text, 'abc');
      expect(g.reverted, isFalse);
    });

    test('từ đệm thêm bớt không bị coi là đại từ', () {
      final g = guardProofreadLine('yêu em ơi', 'yêu em');
      expect(g.text, 'yêu em');
      expect(g.reverted, isFalse);
    });
  });

  group('mergeProofread', () {
    final original = [
      const LyricLine(time: Duration(seconds: 1), text: 'anh yêu em'),
      const LyricLine(time: Duration(seconds: 5), text: 'toi nho'),
      const LyricLine(time: Duration(seconds: 9), text: 'la la la'),
    ];

    test('giữ số dòng, mốc thời gian; chỉ số thiếu giữ câu gốc', () {
      final r = mergeProofread(original, {0: 'em yêu anh', 1: 'tôi nhớ'});
      expect(r.lines.length, 3);
      expect(r.lines.map((l) => l.time), original.map((l) => l.time));
      expect(r.lines[0].text, 'anh yêu em');
      expect(r.lines[1].text, 'tôi nhớ');
      expect(r.lines[2].text, 'la la la');
      expect(r.changedLines, 1);
      expect(r.protectedWords, 2);
      expect(r.changes.single, ('toi nho', 'tôi nhớ'));
    });

    test('chỉ số lạ/rỗng bị bỏ qua, câu lệch bị revert', () {
      final r = mergeProofread(original, {
        7: 'thừa',
        1: '',
        2: 'hoàn toàn khác biệt nhau',
      });
      expect(r.lines.length, 3);
      expect(r.lines[1].text, 'toi nho');
      expect(r.lines[2].text, 'la la la');
      expect(r.revertedLines, 1);
      expect(r.changedLines, 0);
    });

    test('lời thường (time null) vẫn hoạt động', () {
      final plain = [const LyricLine(text: 'toi yeu em')];
      final r = mergeProofread(plain, {0: 'tôi yêu em'});
      expect(r.lines.single.time, isNull);
      expect(r.lines.single.text, 'tôi yêu em');
    });
  });
}
