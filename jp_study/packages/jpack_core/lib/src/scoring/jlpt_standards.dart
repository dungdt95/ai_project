/// Hằng số chuẩn JLPT (từ 2020) — bảng ở §2.4 kế hoạch.
library;

class StandardGroup {
  const StandardGroup(this.id, this.title, {this.max = 60, this.cutoff = 19});

  final String id, title;
  final int max, cutoff;
}

class StandardSection {
  const StandardSection(this.id, this.title, this.minutes);

  final String id, title;
  final int minutes;
}

class JlptStandard {
  const JlptStandard({
    required this.level,
    required this.sections,
    required this.groups,
    required this.passTotal,
  });

  final String level;
  final List<StandardSection> sections;
  final List<StandardGroup> groups;
  final int passTotal;

  int get totalMax => groups.fold(0, (a, g) => a + g.max);
}

const _langReadingN4N5 = StandardGroup('lang_reading', 'Kiến thức ngôn ngữ · Đọc hiểu', max: 120, cutoff: 38);
const _listening = StandardGroup('listening', 'Nghe hiểu');
const _language = StandardGroup('language', 'Kiến thức ngôn ngữ');
const _reading = StandardGroup('reading', 'Đọc hiểu');

const jlptStandards = <String, JlptStandard>{
  'N1': JlptStandard(
    level: 'N1',
    sections: [StandardSection('lang_reading', 'Ngôn ngữ · Đọc hiểu', 110), StandardSection('listening', 'Nghe hiểu', 55)],
    groups: [_language, _reading, _listening],
    passTotal: 100,
  ),
  'N2': JlptStandard(
    level: 'N2',
    sections: [StandardSection('lang_reading', 'Ngôn ngữ · Đọc hiểu', 105), StandardSection('listening', 'Nghe hiểu', 50)],
    groups: [_language, _reading, _listening],
    passTotal: 90,
  ),
  'N3': JlptStandard(
    level: 'N3',
    sections: [
      StandardSection('vocab', 'Từ vựng', 30),
      StandardSection('grammar_reading', 'Ngữ pháp · Đọc hiểu', 70),
      StandardSection('listening', 'Nghe hiểu', 40),
    ],
    groups: [_language, _reading, _listening],
    passTotal: 95,
  ),
  'N4': JlptStandard(
    level: 'N4',
    sections: [
      StandardSection('vocab', 'Từ vựng', 25),
      StandardSection('grammar_reading', 'Ngữ pháp · Đọc hiểu', 55),
      StandardSection('listening', 'Nghe hiểu', 35),
    ],
    groups: [_langReadingN4N5, _listening],
    passTotal: 90,
  ),
  'N5': JlptStandard(
    level: 'N5',
    sections: [
      StandardSection('vocab', 'Từ vựng', 20),
      StandardSection('grammar_reading', 'Ngữ pháp · Đọc hiểu', 40),
      StandardSection('listening', 'Nghe hiểu', 30),
    ],
    groups: [_langReadingN4N5, _listening],
    passTotal: 80,
  ),
};
