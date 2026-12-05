import 'dart:convert';

import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/models/category.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_data.dart';

Map<String, Object?> copy(Map<String, Object?> m) =>
    jsonDecode(jsonEncode(m)) as Map<String, Object?>;

/// Phải ném DataFormatException (tiếng Việt, không rỗng), không phải TypeError.
void expectFormatError(Object? json) {
  expect(
    () => CategoryCatalog.fromJson(json),
    throwsA(
      isA<DataFormatException>().having(
        (e) => e.message,
        'message',
        isNotEmpty,
      ),
    ),
  );
}

Map<String, Object?> cat(void Function(Map<String, Object?> c) edit) {
  final c = copy(validCategoryJson());
  edit(c);
  return catalogJson([c]);
}

Map<String, Object?> slot(Map<String, Object?> c, int i) =>
    (c['slots']! as List)[i] as Map<String, Object?>;
Map<String, Object?> question(Map<String, Object?> c, int i) =>
    (c['questions']! as List)[i] as Map<String, Object?>;

void main() {
  group('danh mục sai kiểu / thiếu trường → DataFormatException', () {
    final cases = <String, Map<String, Object?> Function()>{
      '"required" là chuỗi': () => cat((c) => slot(c, 0)['required'] = 'true'),
      '"required" là số': () => cat((c) => slot(c, 0)['required'] = 1),
      'slots là chuỗi': () => cat((c) => c['slots'] = 'abc'),
      'slots thiếu': () => cat((c) => c.remove('slots')),
      'slots là map': () => cat((c) => c['slots'] = {'a': 1}),
      'slots rỗng': () => cat((c) => c['slots'] = <Object?>[]),
      'một ô là null': () => cat((c) => (c['slots']! as List)[0] = null),
      'một ô là chuỗi': () => cat((c) => (c['slots']! as List)[0] = 'x'),
      'ô thiếu id': () => cat((c) => slot(c, 0).remove('id')),
      'ô id rỗng': () => cat((c) => slot(c, 0)['id'] = '  '),
      'ô id là số': () => cat((c) => slot(c, 0)['id'] = 7),
      'ô title null': () => cat((c) => slot(c, 0)['title'] = null),
      'ô tip là số': () => cat((c) => slot(c, 0)['tip'] = 5),
      'questions là chuỗi': () => cat((c) => c['questions'] = 'x'),
      'câu hỏi là số': () => cat((c) => (c['questions']! as List)[0] = 3),
      'type là số': () => cat((c) => question(c, 0)['type'] = 3),
      'type thiếu': () => cat((c) => question(c, 0).remove('type')),
      'options là chuỗi': () => cat((c) => question(c, 0)['options'] = 'a'),
      'options chứa số': () => cat((c) => question(c, 0)['options'] = ['a', 1]),
      'options rỗng ở choice': () => cat((c) => question(c, 0)['options'] = []),
      'label rỗng': () => cat((c) => question(c, 2)['label'] = ''),
      'modules là chuỗi': () => cat((c) => c['modules'] = 'identify'),
      'modules chứa số': () => cat((c) => c['modules'] = ['identify', 2]),
      'modules thiếu': () => cat((c) => c.remove('modules')),
      'modules rỗng': () => cat((c) => c['modules'] = <Object?>[]),
      'optionalModules sai kiểu': () => cat((c) => c['optionalModules'] = 5),
      'name null': () => cat((c) => c['name'] = null),
      'name rỗng': () => cat((c) => c['name'] = ''),
      'id danh mục thiếu': () => cat((c) => c.remove('id')),
      'aiHints là số': () => cat((c) => c['aiHints'] = 1),
      'icon là số': () => cat((c) => c['icon'] = 1),
      'trùng id câu hỏi': () =>
          cat((c) => question(c, 1)['id'] = question(c, 0)['id']),
      'version là chuỗi': () => {...cat((_) {}), 'version': '1'},
      'version thiếu': () => cat((_) {})..remove('version'),
      'version là số thực lẻ': () => {...cat((_) {}), 'version': 1.5},
      'version null': () => {...cat((_) {}), 'version': null},
      'categories null': () => {'version': 1, 'categories': null},
      'categories là map': () => {
        'version': 1,
        'categories': <String, Object?>{},
      },
      'categories thiếu': () => <String, Object?>{'version': 1},
      'danh mục là mảng thay vì object': () => {
        'version': 1,
        'categories': [<Object?>[]],
      },
      'danh mục là null': () => {
        'version': 1,
        'categories': [null],
      },
    };
    for (final e in cases.entries) {
      test(e.key, () => expectFormatError(e.value()));
    }

    test('gốc JSON là null / số / mảng / chuỗi', () {
      for (final raw in [null, 1, <Object?>[], 'x', true]) {
        expectFormatError(raw);
      }
    });

    test('khoá JSON không phải chuỗi không thể xảy ra từ jsonDecode, nhưng '
        'Map<int,..> truyền tay bị từ chối', () {
      expectFormatError(<int, Object?>{1: 'a'});
    });
  });

  group('giá trị hợp lệ ở biên', () {
    test('version lạ (0, âm, rất lớn) vẫn đọc được và giữ nguyên', () {
      for (final v in [0, -3, 999999999]) {
        final json = {...cat((_) {}), 'version': v};
        expect(CategoryCatalog.fromJson(json).version, v);
      }
    });

    test('version 2.0 (số thực nguyên) được chấp nhận là 2', () {
      final json = {...cat((_) {}), 'version': 2.0};
      expect(CategoryCatalog.fromJson(json).version, 2);
    });

    test('trường thừa/không biết bị bỏ qua', () {
      final json = cat((c) {
        c['extra'] = {'x': 1};
        slot(c, 0)['moi'] = true;
      });
      expect(CategoryCatalog.fromJson(json).categories, hasLength(1));
    });

    test('danh mục không có câu hỏi / thiếu description, icon, aiHints', () {
      final json = cat((c) {
        c.remove('questions');
        c.remove('description');
        c.remove('icon');
        c.remove('aiHints');
      });
      final c = CategoryCatalog.fromJson(json).categories.single;
      expect(c.questions, isEmpty);
      expect(c.icon, '');
    });

    test('mọi ô đều bắt buộc, hoặc chỉ một ô bắt buộc đều hợp lệ', () {
      final all = cat((c) {
        for (var i = 0; i < 2; i++) {
          slot(c, i)['required'] = true;
        }
      });
      expect(
        CategoryCatalog.fromJson(all).categories.single.requiredSlots,
        hasLength(2),
      );
    });

    test('ô thiếu "required" mặc định false (nên cần ô khác bắt buộc)', () {
      final ok = cat((c) => slot(c, 1).remove('required'));
      expect(
        CategoryCatalog.fromJson(ok).categories.single.slots[1].required,
        isFalse,
      );
      final bad = cat((c) {
        slot(c, 0).remove('required');
        slot(c, 1).remove('required');
      });
      expectFormatError(bad);
    });

    test('tiếng Việt có dấu, emoji và chuỗi dài trong tên/tiêu đề', () {
      final json = cat((c) {
        c['name'] = 'Cây cảnh 🌿 ' * 50;
        slot(c, 0)['title'] = 'Ảnh toàn cảnh – ừ ử ữ';
      });
      expect(
        CategoryCatalog.fromJson(json).categories.single.name.length,
        greaterThan(400),
      );
    });

    test('byId với id không tồn tại/rỗng → null', () {
      final catalog = fakeCatalog();
      expect(catalog.byId('zzz'), isNull);
      expect(catalog.byId(''), isNull);
      expect(catalog.categories.first.slotById('x'), isNull);
    });
  });

  group('CategoryRepository với nội dung file bất thường', () {
    Future<Object> load(String text) async {
      try {
        await CategoryRepository(() async => text).load();
      } on Object catch (e) {
        return e;
      }
      fail('mong đợi lỗi');
    }

    for (final text in [
      '',
      '   ',
      'null',
      '[]',
      '"x"',
      '123',
      '{}',
      '{"version":1}',
      '{"version":1,"categories":[]}',
      '\u0000',
    ]) {
      test('nội dung "${text.replaceAll('\u0000', r'\0')}"', () async {
        expect(await load(text), isA<DataFormatException>());
      });
    }

    test(
      'lỗi đọc asset lan ra và lần gọi sau thử lại được (không cache lỗi)',
      () async {
        var n = 0;
        final repo = CategoryRepository(() async {
          n++;
          if (n == 1) throw StateError('asset thiếu');
          return jsonEncode(catalogJson([validCategoryJson()]));
        });
        await expectLater(repo.load(), throwsA(isA<StateError>()));
        expect((await repo.load()).categories, hasLength(1));
      },
    );

    test('JSON hợp lệ nhưng nội dung sai không bị cache', () async {
      var good = false;
      final repo = CategoryRepository(
        () async =>
            good ? jsonEncode(catalogJson([validCategoryJson()])) : '{}',
      );
      await expectLater(repo.load(), throwsA(isA<DataFormatException>()));
      good = true;
      expect((await repo.load()).categories, hasLength(1));
    });
  });
}
