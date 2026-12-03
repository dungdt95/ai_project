import 'dart:convert';
import 'dart:io';

import 'package:cooking_app/models/skill_validator.dart';
import 'package:cooking_app/models/tip.dart';
import 'package:cooking_app/models/tip_validator.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _tip({
  String id = 't1',
  Map<String, Object?> overrides = const {},
}) => {
  'id': id,
  'type': 'tip',
  'category': 'so_che',
  'question': 'Hỏi?',
  'answer': 'Trả lời.',
  'keywords': ['hoi'],
  ...overrides,
};

Map<String, Object?> _sub({
  String id = 's1',
  Map<String, Object?> overrides = const {},
}) => {
  'id': id,
  'type': 'substitute',
  'ingredient': 'Giấm',
  'options': [
    {'name': 'Chanh', 'ratio': '1:1', 'note': 'Ghi chú'},
  ],
  'keywords': ['giam'],
  ...overrides,
};

Map<String, Object?> _content({
  List<Map<String, Object?>>? tips,
  List<Map<String, Object?>>? subs,
  Object? version = 1,
}) => {
  'contentVersion': version,
  'tips': tips ?? [_tip()],
  'substitutes': subs ?? [_sub()],
};

String _error(Object? json) {
  try {
    TipContentValidator.parse(json);
  } on TipFormatException catch (e) {
    return '${e.path}|${e.message}';
  }
  fail('Đáng lẽ phải ném TipFormatException');
}

void main() {
  group('TipContentValidator (dữ liệu tổng hợp)', () {
    test('nội dung hợp lệ được nạp', () {
      final c = TipContentValidator.parse(_content());
      expect(c.tips.single.category, TipCategory.soChe);
      expect(c.substitutes.single.options.single.name, 'Chanh');
    });

    test('không phải đối tượng / thiếu contentVersion', () {
      expect(_error([]), startsWith('tips|'));
      expect(_error(_content(version: 'x')), startsWith('contentVersion|'));
    });

    test('id trùng (kể cả giữa mẹo và thay thế)', () {
      expect(
        _error(
          _content(
            tips: [
              _tip(id: 'a'),
              _tip(id: 'a'),
            ],
          ),
        ),
        contains('trùng'),
      );
      expect(
        _error(
          _content(
            tips: [_tip(id: 'a')],
            subs: [_sub(id: 'a')],
          ),
        ),
        contains('trùng'),
      );
    });

    test('nhóm lạ, thiếu câu hỏi/đáp, thiếu từ khoá, loại sai', () {
      expect(
        _error(
          _content(
            tips: [
              _tip(overrides: {'category': 'khac'}),
            ],
          ),
        ),
        startsWith('tips[0].category|'),
      );
      expect(
        _error(
          _content(
            tips: [
              _tip(overrides: {'question': ' '}),
            ],
          ),
        ),
        startsWith('tips[0].question|'),
      );
      expect(
        _error(
          _content(
            tips: [
              _tip(overrides: {'answer': null}),
            ],
          ),
        ),
        startsWith('tips[0].answer|'),
      );
      expect(
        _error(
          _content(
            tips: [
              _tip(overrides: {'keywords': <String>[]}),
            ],
          ),
        ),
        startsWith('tips[0].keywords|'),
      );
      expect(
        _error(
          _content(
            tips: [
              _tip(overrides: {'type': 'substitute'}),
            ],
          ),
        ),
        startsWith('tips[0].type|'),
      );
    });

    test('thay thế: options rỗng / thiếu tỉ lệ / thiếu ghi chú', () {
      expect(
        _error(
          _content(
            subs: [
              _sub(overrides: {'options': <Object?>[]}),
            ],
          ),
        ),
        startsWith('substitutes[0].options|'),
      );
      expect(
        _error(
          _content(
            subs: [
              _sub(
                overrides: {
                  'options': [
                    {'name': 'A', 'ratio': '', 'note': 'n'},
                  ],
                },
              ),
            ],
          ),
        ),
        startsWith('substitutes[0].options[0].ratio|'),
      );
      expect(
        _error(
          _content(
            subs: [
              _sub(
                overrides: {
                  'options': [
                    {'name': 'A', 'ratio': '1:1'},
                  ],
                },
              ),
            ],
          ),
        ),
        startsWith('substitutes[0].options[0].note|'),
      );
    });

    test('mẹo và thay thế rỗng hoàn toàn bị từ chối', () {
      expect(_error(_content(tips: [], subs: [])), startsWith('tips|'));
    });
  });

  group('tips_vi.json (file asset thật)', () {
    final json = jsonDecode(
      File('assets/data/tips_vi.json').readAsStringSync(),
    );
    final content = TipContentValidator.parse(json);

    test('đủ số lượng: ≥ 40 mẹo, mỗi nhóm ≥ 6, ≥ 30 thay thế', () {
      expect(
        content.tips.length,
        greaterThanOrEqualTo(TipContentValidator.minTips),
      );
      for (final c in TipCategory.values) {
        expect(
          content.countOf(c),
          greaterThanOrEqualTo(TipContentValidator.minTipsPerCategory),
          reason: 'nhóm ${c.code}',
        );
      }
      expect(
        content.substitutes.length,
        greaterThanOrEqualTo(TipContentValidator.minSubstitutes),
      );
    });

    test('mọi mục có nội dung đủ dài, có tiếng Việt có dấu', () {
      for (final t in content.tips) {
        expect(t.answer.length, greaterThan(60), reason: t.id);
        expect(t.question.endsWith('?'), isTrue, reason: t.id);
      }
      for (final s in content.substitutes) {
        for (final o in s.options) {
          expect(o.note.length, greaterThan(10), reason: s.id);
        }
      }
    });

    test('relatedTipIds của lộ trình đều trỏ tới mẹo có thật (kiểm chéo)', () {
      final skills = SkillContentValidator.parse(
        jsonDecode(File('assets/data/skills_vi.json').readAsStringSync()),
        tipIds: {for (final t in content.tips) t.id},
      );
      for (final s in skills.skills) {
        expect(s.relatedTipIds, isNotEmpty, reason: s.id);
      }
      // Mỗi mẹo liên kết ngược được tới ≥ 1 kỹ năng khi có trong relatedTipIds.
      final linked = {for (final s in skills.skills) ...s.relatedTipIds};
      for (final id in linked) {
        expect(skills.skillsForTip(id), isNotEmpty);
      }
    });

    test('an toàn thực phẩm: lòng đào, mật ong, đồ mốc có ghi chú đúng', () {
      final egg = content.tipById('tip-luoc-trung')!;
      expect(egg.answer, contains('lòng đào'));
      expect(egg.answer, contains('trẻ nhỏ'));
      expect(egg.answer, contains('bà bầu'));
      final honey = content.entryById('sub-mat-ong')! as Substitute;
      expect(
        honey.options.map((o) => o.note).join(' '),
        contains('dưới 1 tuổi'),
      );
      final mold = content.tipById('tip-bao-quan-do-an-chin')!;
      expect(mold.answer, contains('không gỡ phần mốc'));
      // Không mẹo nào khuyên ăn đồ mốc/hỏng.
      for (final t in content.tips) {
        expect(t.answer.toLowerCase(), isNot(contains('vẫn ăn được')));
      }
    });
  });

  group('tìm kiếm và thay thế', () {
    final content = TipContentValidator.parse(
      jsonDecode(File('assets/data/tips_vi.json').readAsStringSync()),
    );

    test('tìm không dấu và có dấu cho cùng kết quả', () {
      final a = content.search('khu tanh ca').map((e) => e.id).toList();
      final b = content.search('khử tanh cá').map((e) => e.id).toList();
      expect(a, b);
      expect(a.first, 'tip-khu-tanh-ca');
    });

    test('khớp theo nguyên liệu của mục thay thế và theo keywords', () {
      expect(content.search('giam').map((e) => e.id), contains('sub-giam'));
      expect(
        content.search('com nhao').map((e) => e.id),
        contains('tip-cuu-com-nhao'),
      );
    });

    test('mọi từ phải khớp; từ vô nghĩa → rỗng; truy vấn rỗng → tất cả', () {
      expect(content.search('xyzxyz'), isEmpty);
      expect(content.search('ca xyzxyz'), isEmpty);
      expect(content.search('  '), hasLength(content.all.length));
    });

    test('lọc nhóm và lọc thay thế', () {
      final cuu = content.search('', filter: TipFilter.cuuBep);
      expect(cuu, isNotEmpty);
      expect(
        cuu.every((e) => e is Tip && e.category == TipCategory.cuuBep),
        isTrue,
      );
      final subs = content.search('', filter: TipFilter.substitute);
      expect(subs.length, content.substitutes.length);
      expect(subs.every((e) => e is Substitute), isTrue);
      // Lọc nhóm + từ khoá.
      expect(
        content.search('com', filter: TipFilter.baoQuan).map((e) => e.id),
        contains('tip-bao-quan-com-thua'),
      );
    });

    test('substituteFor khớp theo cụm từ, không dấu', () {
      String? idFor(String n) => content.substituteFor(n)?.id;
      expect(idFor('Dầu hào'), 'sub-dau-hao');
      expect(idFor('dau hao'), 'sub-dau-hao');
      expect(idFor('Nước me'), 'sub-me');
      expect(idFor('Cà chua'), 'sub-ca-chua');
      expect(idFor('Gừng'), 'sub-gung');
      expect(idFor('Nước mắm ngon'), 'sub-nuoc-mam');
      expect(idFor('Nước dừa tươi'), 'sub-nuoc-dua');
      expect(idFor('Nước cốt chanh'), 'sub-chanh');
      expect(idFor('Hành tím'), 'sub-hanh-tim');
    });

    test('substituteFor không khớp nhầm theo mảnh chữ', () {
      expect(content.substituteFor('Cá lóc cắt khúc'), isNull);
      expect(content.substituteFor('Thịt heo xay'), isNull);
      expect(content.substituteFor('Muối'), isNull);
      expect(content.substituteFor(''), isNull);
      expect(content.substituteFor('Dưa leo'), isNull);
      // Chỉ khác dấu: tên có dấu thì so khớp có dấu.
      expect(content.substituteFor('Mè rang'), isNull);
      expect(content.substituteFor('Thịt bò thăn'), isNull);
      expect(content.substituteFor('Bơ lạt')?.id, 'sub-bo');
      expect(content.substituteFor('mè'), isNull);
      expect(content.substituteFor('bo lat')?.id, 'sub-bo'); // gõ không dấu
      expect(content.substituteFor('Mẻ')?.id, 'sub-me-chua');
      expect(content.substituteFor('Cơm mẻ')?.id, 'sub-me-chua');
      expect(content.substituteFor('Me')?.id, 'sub-me');
    });

    test('matchNames tách tên trong ngoặc', () {
      final me = content.substitutes.firstWhere((s) => s.id == 'sub-me');
      expect(me.matchNames, ['me', 'nuoc me']);
      expect(me.rawNames, ['me', 'nước me']);
    });
  });
}
