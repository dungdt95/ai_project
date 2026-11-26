import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

/// [correct] câu đúng trên [total] câu (mỗi câu [points] điểm) của nhóm [group].
List<ScoredItem> items(String group, int total, int correct, {int points = 1}) => [
      for (var i = 0; i < total; i++) ScoredItem(scoreGroup: group, points: points, correct: i < correct),
    ];

const n5Groups = [
  GroupSpec(id: 'lang_reading', title: 'Kiến thức ngôn ngữ · Đọc hiểu', max: 120, cutoff: 38),
  GroupSpec(id: 'listening', title: 'Nghe hiểu', max: 60, cutoff: 19),
];

const n3Groups = [
  GroupSpec(id: 'language', title: 'Kiến thức ngôn ngữ', max: 60, cutoff: 19),
  GroupSpec(id: 'reading', title: 'Đọc hiểu', max: 60, cutoff: 19),
  GroupSpec(id: 'listening', title: 'Nghe hiểu', max: 60, cutoff: 19),
];

void main() {
  test('N5 đỗ: 75% mỗi nhóm → 90 + 45 = 135 ≥ 80', () {
    final r = scoreExam(
      passTotal: 80,
      groups: n5Groups,
      items: [...items('lang_reading', 20, 15), ...items('listening', 8, 6)],
    );
    expect(r.groupScores, {'lang_reading': 90, 'listening': 45});
    expect(r.total, 135);
    expect(r.passed, isTrue);
    expect(r.failedGroups, isEmpty);
  });

  test('N5 liệt nhóm Ngôn ngữ: 6/20 → 36 < 38 dù tổng 36+60 = 96 ≥ 80', () {
    final r = scoreExam(
      passTotal: 80,
      groups: n5Groups,
      items: [...items('lang_reading', 20, 6), ...items('listening', 8, 8)],
    );
    expect(r.total, 96);
    expect(r.passed, isFalse);
    expect(r.failedGroups.map((g) => g.id), ['lang_reading']);
    expect(r.failureReasons.single, contains('Liệt phần Kiến thức ngôn ngữ · Đọc hiểu'));
  });

  test('N3 tổng 110, Nghe 15 → TRƯỢT "Liệt phần Nghe hiểu"', () {
    // language 48 + reading 47 + listening 15 = 110
    final r = scoreExam(
      passTotal: 95,
      groups: n3Groups,
      items: [...items('language', 60, 48), ...items('reading', 60, 47), ...items('listening', 60, 15)],
    );
    expect(r.groupScores, {'language': 48, 'reading': 47, 'listening': 15});
    expect(r.total, 110);
    expect(r.total >= 95, isTrue); // đủ tổng nhưng vẫn trượt vì điểm liệt
    expect(r.passed, isFalse);
    expect(r.failedGroups.map((g) => g.id), ['listening']);
    expect(r.failureReasons.first, startsWith('Liệt phần Nghe hiểu'));
  });

  test('đủ cutoff nhưng tổng thấp → trượt, không có nhóm liệt', () {
    final r = scoreExam(
      passTotal: 80,
      groups: n5Groups,
      items: [...items('lang_reading', 10, 4), ...items('listening', 10, 4)], // 48 + 24 = 72
    );
    expect(r.total, 72);
    expect(r.failedGroups, isEmpty);
    expect(r.passed, isFalse);
    expect(r.belowPassTotal, isTrue);
    expect(r.failureReasons.single, contains('Tổng điểm 72'));
  });

  test('đúng mốc biên: tổng = pass_total và điểm = cutoff vẫn đỗ', () {
    // lang 120*(38/120)=38, listening 60*(19/60)=19 → tổng 57 < 80, nên đặt passTotal = 57
    final r = scoreExam(
      passTotal: 57,
      groups: n5Groups,
      items: [...items('lang_reading', 120, 38), ...items('listening', 60, 19)],
    );
    expect(r.groupScores, {'lang_reading': 38, 'listening': 19});
    expect(r.passed, isTrue);
  });

  test('câu bỏ trống = sai (correct=false) và vẫn tính vào mẫu số', () {
    final r = scoreExam(
      passTotal: 0,
      groups: const [GroupSpec(id: 'g', title: 'G', max: 180, cutoff: 0)],
      items: items('g', 4, 1),
    );
    expect(r.groups.single.totalPoints, 4);
    expect(r.total, 45);
  });

  test('points ≠ 1: câu 3 điểm đúng, 2 câu 1 điểm sai → 3/5', () {
    final r = scoreExam(
      passTotal: 0,
      groups: const [GroupSpec(id: 'g', title: 'G', max: 100, cutoff: 0)],
      items: const [
        ScoredItem(scoreGroup: 'g', points: 3, correct: true),
        ScoredItem(scoreGroup: 'g', points: 1, correct: false),
        ScoredItem(scoreGroup: 'g', points: 1, correct: false),
      ],
    );
    expect(r.groups.single.earnedPoints, 3);
    expect(r.total, 60);
  });

  test('làm tròn: 60 × 1/3 = 20, 60 × 2/3 = 40; nhóm không có câu = 0', () {
    final r = scoreExam(
      passTotal: 0,
      groups: const [
        GroupSpec(id: 'a', title: 'A', max: 60, cutoff: 0),
        GroupSpec(id: 'b', title: 'B', max: 60, cutoff: 0),
        GroupSpec(id: 'c', title: 'C', max: 60, cutoff: 0),
      ],
      items: [...items('a', 3, 1), ...items('b', 3, 2)],
    );
    expect(r.groupScores, {'a': 20, 'b': 40, 'c': 0});
  });

  group('hằng số chuẩn', () {
    test('mọi cấp: tổng max = 180', () {
      for (final s in jlptStandards.values) {
        expect(s.totalMax, examTotalMax, reason: s.level);
      }
    });

    test('N5/N4 có 2 nhóm, N3/N2/N1 có 3 nhóm', () {
      expect(jlptStandards['N5']!.groups.map((g) => '${g.max}/${g.cutoff}'), ['120/38', '60/19']);
      expect(jlptStandards['N3']!.groups.length, 3);
      expect(jlptStandards.keys, ['N1', 'N2', 'N3', 'N4', 'N5']);
    });

    test('mức đỗ và thời gian theo bảng §2.4', () {
      expect({for (final s in jlptStandards.values) s.level: s.passTotal}, {'N1': 100, 'N2': 90, 'N3': 95, 'N4': 90, 'N5': 80});
      expect(jlptStandards['N5']!.sections.map((s) => s.minutes), [20, 40, 30]);
      expect(jlptStandards['N3']!.sections.map((s) => s.minutes), [30, 70, 40]);
      expect(jlptStandards['N1']!.sections.map((s) => s.minutes), [110, 55]);
      expect(jlptStandards['N2']!.sections.map((s) => s.minutes), [105, 50]);
    });
  });
}
