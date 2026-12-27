import 'package:flutter_test/flutter_test.dart';
import 'package:tqmth_helper/core/utils/name_matcher.dart';

void main() {
  test('matchKnownName fixes Vietnamese diacritic errors', () {
    final res = matchKnownName('Hien Tai Pho Ta', kKnownTacticDictionary);
    expect(res.matched, 'Hiền Tài Phò Tá');
    expect(res.status, NameMatchStatus.diacriticFixed);
    expect(res.wasAutoFixed, isTrue);
  });

  test('matchKnownName recovers truncated 2-line wrapped tactic names', () {
    final r1 = matchKnownName('Lửa Rực Đốt', kKnownTacticDictionary);
    expect(r1.matched, 'Lửa Rực Đốt Doanh');
    expect(r1.status, NameMatchStatus.prefixFixed);

    final r2 = matchKnownName('Vạch Đường Chỉ', kKnownTacticDictionary);
    expect(r2.matched, 'Vạch Đường Chỉ Lối');
    expect(r2.status, NameMatchStatus.prefixFixed);

    final r3 = matchKnownName('Thần Linh Giúp', kKnownTacticDictionary);
    expect(r3.matched, 'Thần Linh Giúp Sức');
    expect(r3.status, NameMatchStatus.prefixFixed);

    final r4 = matchKnownName('Chặn Đường', kKnownTacticDictionary);
    expect(r4.matched, 'Chặn Đường Lương Địch');
    expect(r4.status, NameMatchStatus.prefixFixed);
  });

  test('matchKnownName fixes minor OCR typos via fuzzy similarity', () {
    final res = matchKnownName('Thần Lnh Giúp Sức', kKnownTacticDictionary);
    expect(res.matched, 'Thần Linh Giúp Sức');
    expect(res.status, NameMatchStatus.fuzzyFixed);

    final gen = matchKnownName('Gia Cat Luong', kKnownGeneralDictionary);
    expect(gen.matched, 'Gia Cát Lượng');
    expect(gen.status, NameMatchStatus.diacriticFixed);
  });

  test('matchKnownName keeps truly unknown tactic as unmatched without mangling',
      () {
    final res = matchKnownName('Bí Kỹ Hoàng Kim Mới', kKnownTacticDictionary);
    expect(res.matched, 'Bí Kỹ Hoàng Kim Mới');
    expect(res.status, NameMatchStatus.unmatched);
    expect(res.wasAutoFixed, isFalse);
  });
}
