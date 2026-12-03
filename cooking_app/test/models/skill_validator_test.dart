import 'dart:convert';
import 'dart:io';

import 'package:cooking_app/models/skill.dart';
import 'package:cooking_app/models/skill_validator.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _skill({
  String id = 's1',
  String levelId = 'level-1',
  int order = 1,
  Map<String, Object?> overrides = const {},
}) => {
  'id': id,
  'levelId': levelId,
  'order': order,
  'title': 'Kỹ năng $id',
  'summary': 'Tóm tắt',
  'estimatedMinutes': 10,
  'sections': [
    {'heading': 'Vì sao', 'body': 'Nội dung'},
    {
      'heading': 'Các bước',
      'bullets': ['Bước 1', 'Bước 2'],
    },
    {
      'heading': 'Lỗi',
      'bullets': ['Lỗi 1'],
    },
  ],
  'keyPoints': ['Ý 1', 'Ý 2', 'Ý 3'],
  'practiceRecipeIds': ['builtin-a'],
  'relatedTipIds': <String>[],
  ...overrides,
};

Map<String, Object?> _content({
  List<Map<String, Object?>>? skills,
  List<Map<String, Object?>>? levels,
  Object? version = 1,
}) => {
  'contentVersion': version,
  'levels':
      levels ??
      [
        {'id': 'level-1', 'order': 1, 'title': 'Cấp 1', 'description': 'Mô tả'},
        {'id': 'level-2', 'order': 2, 'title': 'Cấp 2', 'description': 'Mô tả'},
      ],
  'skills': skills ?? [_skill()],
};

String _error(Object? json, {Set<String>? recipes, Set<String>? tips}) {
  try {
    SkillContentValidator.parse(json, recipeIds: recipes, tipIds: tips);
  } on SkillFormatException catch (e) {
    return '${e.path}|${e.message}';
  }
  fail('Đáng lẽ phải ném SkillFormatException');
}

void main() {
  group('SkillContentValidator (dữ liệu tổng hợp)', () {
    test('nội dung hợp lệ được nạp, sắp theo cấp rồi order', () {
      final c = SkillContentValidator.parse(
        _content(
          skills: [
            _skill(id: 'b', levelId: 'level-2', order: 1),
            _skill(id: 'a2', order: 2),
            _skill(id: 'a1', order: 1),
          ],
        ),
        recipeIds: {'builtin-a'},
      );
      expect(c.skills.map((s) => s.id), ['a1', 'a2', 'b']);
      expect(c.levels.map((l) => l.id), ['level-1', 'level-2']);
    });

    test('không phải đối tượng / thiếu contentVersion', () {
      expect(_error([]), startsWith('skills|'));
      expect(_error(_content(version: '1')), startsWith('contentVersion|'));
    });

    test('id kỹ năng trùng, id cấp trùng, order trùng trong cấp', () {
      expect(
        _error(
          _content(
            skills: [
              _skill(id: 'x'),
              _skill(id: 'x', order: 2),
            ],
          ),
        ),
        contains('trùng'),
      );
      expect(
        _error(
          _content(
            levels: [
              {'id': 'l', 'order': 1, 'title': 'a', 'description': 'b'},
              {'id': 'l', 'order': 2, 'title': 'a', 'description': 'b'},
            ],
            skills: [_skill(levelId: 'l')],
          ),
        ),
        startsWith('levels[1].id|'),
      );
      expect(
        _error(
          _content(
            skills: [
              _skill(id: 'x'),
              _skill(id: 'y'),
            ],
          ),
        ),
        startsWith('skills[1].order|'),
      );
      // Cùng order nhưng khác cấp thì hợp lệ.
      SkillContentValidator.parse(
        _content(
          skills: [
            _skill(id: 'x'),
            _skill(id: 'y', levelId: 'level-2'),
          ],
        ),
      );
    });

    test('levelId không tồn tại', () {
      final m = _error(_content(skills: [_skill(levelId: 'level-9')]));
      expect(m, startsWith('skills[0].levelId|'));
      expect(m, contains('level-9'));
    });

    test('section phải có body hoặc bullets; số section 3–5', () {
      expect(
        _error(
          _content(
            skills: [
              _skill(
                overrides: {
                  'sections': [
                    {'heading': 'A', 'body': 'x'},
                    {'heading': 'B', 'body': 'x'},
                    {'heading': 'Trống'},
                  ],
                },
              ),
            ],
          ),
        ),
        startsWith('skills[0].sections[2]|'),
      );
      expect(
        _error(
          _content(
            skills: [
              _skill(
                overrides: {
                  'sections': [
                    {'heading': 'A', 'body': 'x'},
                  ],
                },
              ),
            ],
          ),
        ),
        contains('từ 3 đến 5 phần'),
      );
    });

    test('keyPoints 3–6, chuỗi rỗng bị từ chối', () {
      expect(
        _error(
          _content(
            skills: [
              _skill(
                overrides: {
                  'keyPoints': ['a', 'b'],
                },
              ),
            ],
          ),
        ),
        contains('từ 3 đến 6 ý chính'),
      );
      expect(
        _error(
          _content(
            skills: [
              _skill(
                overrides: {
                  'keyPoints': ['a', '  ', 'c'],
                },
              ),
            ],
          ),
        ),
        startsWith('skills[0].keyPoints[1]|'),
      );
    });

    test('thiếu/ sai kiểu: title rỗng, estimatedMinutes ngoài phạm vi', () {
      expect(
        _error(
          _content(
            skills: [
              _skill(overrides: {'title': ' '}),
            ],
          ),
        ),
        startsWith('skills[0].title|'),
      );
      expect(
        _error(
          _content(
            skills: [
              _skill(overrides: {'estimatedMinutes': 0}),
            ],
          ),
        ),
        startsWith('skills[0].estimatedMinutes|'),
      );
      expect(
        _error(
          _content(
            skills: [
              _skill(overrides: {'estimatedMinutes': '5'}),
            ],
          ),
        ),
        startsWith('skills[0].estimatedMinutes|'),
      );
    });

    test('kiểm tra chéo món thực hành và mẹo liên quan', () {
      final json = _content(skills: [_skill()]);
      expect(_error(json, recipes: {'builtin-khac'}), contains('builtin-a'));
      SkillContentValidator.parse(json, recipeIds: {'builtin-a'});
      // Không truyền tập id thì bỏ qua kiểm tra chéo (tips_vi.json là của M9).
      SkillContentValidator.parse(
        _content(
          skills: [
            _skill(
              overrides: {
                'relatedTipIds': ['tip-x'],
              },
            ),
          ],
        ),
      );
      expect(
        _error(
          _content(
            skills: [
              _skill(
                overrides: {
                  'relatedTipIds': ['tip-x'],
                },
              ),
            ],
          ),
          tips: {'tip-y'},
        ),
        contains('tip-x'),
      );
      expect(
        _error(
          _content(
            skills: [
              _skill(
                overrides: {
                  'practiceRecipeIds': ['builtin-a', 'builtin-a'],
                },
              ),
            ],
          ),
        ),
        contains('bị lặp'),
      );
    });

    test('kỹ năng chỉ lý thuyết (không món thực hành) hợp lệ', () {
      final c = SkillContentValidator.parse(
        _content(
          skills: [
            _skill(overrides: {'practiceRecipeIds': <String>[]}),
          ],
        ),
      );
      expect(c.skills.single.isTheoryOnly, isTrue);
    });
  });

  group('SkillContent: tiến độ và bài tiếp theo', () {
    final content = SkillContentValidator.parse(
      _content(
        skills: [
          _skill(id: 'a1', order: 1),
          _skill(id: 'a2', order: 2),
          _skill(id: 'b1', levelId: 'level-2', order: 1),
        ],
      ),
    );

    test(
      'nextSkill: chưa xong đầu tiên theo thứ tự; khoá mềm không bỏ qua bài',
      () {
        expect(content.nextSkill({})!.id, 'a1');
        expect(content.nextSkill({'a1'})!.id, 'a2');
        // Làm nhảy cóc bài b1: bài tiếp theo vẫn là a1 (chỉ gợi ý, không chặn).
        expect(content.nextSkill({'b1'})!.id, 'a1');
        expect(content.nextSkill({'a1', 'a2', 'b1'}), isNull);
      },
    );

    test('levelProgress đếm đúng, huy hiệu cấp khi 100%', () {
      final p = content.levelProgress('level-1', {'a1', 'b1'});
      expect((p.done, p.total, p.percent), (1, 2, 50));
      expect(p.isComplete, isFalse);
      expect(content.levelProgress('level-1', {'a1', 'a2'}).isComplete, isTrue);
      expect(content.levelProgress('khong-co', {}).total, 0);
    });

    test('skillsForRecipe', () {
      expect(content.skillsForRecipe('builtin-a'), hasLength(3));
      expect(content.skillsForRecipe('builtin-z'), isEmpty);
    });
  });

  group('file thật assets/data/skills_vi.json', () {
    late SkillContent content;
    late Set<String> recipeIds;
    late Object? rawJson;

    setUpAll(() {
      final seed = jsonDecode(
        File('assets/data/seed_recipes_vi.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      recipeIds = {
        for (final r in seed['recipes'] as List) (r as Map)['id'] as String,
      };
      rawJson = jsonDecode(
        File('assets/data/skills_vi.json').readAsStringSync(),
      );
      content = SkillContentValidator.parse(rawJson, recipeIds: recipeIds);
    });

    test('3 cấp, 17 kỹ năng theo đúng danh sách PLAN §2.2', () {
      expect(content.levels.map((l) => l.id), [
        'level-1',
        'level-2',
        'level-3',
      ]);
      expect(content.skills, hasLength(17));
      expect(content.skillsOfLevel('level-1'), hasLength(7));
      expect(content.skillsOfLevel('level-2'), hasLength(7));
      expect(content.skillsOfLevel('level-3'), hasLength(3));
    });

    test('mỗi kỹ năng: 3–5 section, 3–6 keyPoints, món thực hành tồn tại trong seed', () {
      for (final s in content.skills) {
        expect(s.sections.length, inInclusiveRange(2, 5), reason: s.id);
        expect(s.keyPoints.length, inInclusiveRange(3, 6), reason: s.id);
        for (final r in s.practiceRecipeIds) {
          expect(recipeIds, contains(r), reason: '${s.id} → $r');
        }
      }
    });

    test('chỉ "Bánh không cần lò" được thiếu món thực hành', () {
      final theory = content.skills
          .where((s) => s.isTheoryOnly)
          .map((s) => s.id);
      expect(theory, ['banh-khong-can-lo']);
    });

    test('mỗi kỹ năng có 2–5 mẹo liên quan (tips_vi.json thuộc M9)', () {
      for (final s in content.skills) {
        expect(s.relatedTipIds.length, inInclusiveRange(2, 5), reason: s.id);
        expect(s.relatedTipIds.toSet().length, s.relatedTipIds.length);
      }
    });

    test('an toàn thực phẩm: các bài liên quan có cảnh báo bà bầu/trẻ nhỏ và chín kỹ', () {
      String textOf(String id) {
        final s = content.skillById(id)!;
        return [
          for (final sec in s.sections) ...[?sec.body, ...sec.bullets],
          ...s.keyPoints,
        ].join('\n');
      }

      for (final id in ['luoc', 'chien-trung-ca']) {
        expect(textOf(id), contains('bà bầu'), reason: id);
        expect(textOf(id), contains('trẻ nhỏ'), reason: id);
      }
      expect(textOf('luoc'), contains('chín kỹ'));
      expect(textOf('xao-thit-mem'), contains('chín kỹ'));
    });

    test('mỗi cấp có mô tả; không có chuỗi rỗng (đã kiểm bởi validator)', () {
      expect(content.levels.every((l) => l.description.length > 20), isTrue);
    });
  });

  group('SkillProgress', () {
    test('fromRow/fromJson từ chối dữ liệu sai', () {
      expect(
        SkillProgress.fromRow({
          'skill_id': 'a',
          'completed_at_ms': 5,
          'method': 'cooked',
        })!.method,
        SkillMethod.cooked,
      );
      expect(
        SkillProgress.fromRow({
          'skill_id': 'a',
          'completed_at_ms': 5,
          'method': 'lạ',
        }),
        isNull,
      );
      expect(SkillProgress.fromJson('x'), isNull);
      expect(
        SkillProgress.fromJson({
          'skillId': '',
          'completedAtMs': 1,
          'method': 'manual',
        }),
        isNull,
      );
    });
  });
}
