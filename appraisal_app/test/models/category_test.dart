import 'dart:convert';
import 'dart:io';

import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/models/category.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_data.dart';

Map<String, Object?> deepCopy(Map<String, Object?> m) =>
    jsonDecode(jsonEncode(m)) as Map<String, Object?>;

void expectBad(Object? json, String fragment) {
  expect(
    () => CategoryCatalog.fromJson(json),
    throwsA(
      isA<DataFormatException>().having(
        (e) => e.message,
        'message',
        contains(fragment),
      ),
    ),
  );
}

void main() {
  group('CategoryCatalog hợp lệ', () {
    test('parse và round-trip toJson/fromJson', () {
      final catalog = CategoryCatalog.fromJson(
        catalogJson([validCategoryJson()]),
      );
      final c = catalog.byId('c1');
      expect(c, isNotNull);
      expect(c!.slots.length, 2);
      expect(c.requiredSlots.map((s) => s.id), ['s1']);
      expect(c.questions[3].enablesModule, CategoryModule.authenticity);

      final again = CategoryCatalog.fromJson(
        jsonDecode(jsonEncode(catalog.toJson())),
      );
      expect(jsonEncode(again.toJson()), jsonEncode(catalog.toJson()));
    });

    test('enabledModules bật module tuỳ chọn theo câu trả lời bool', () {
      final c = fakeCategory();
      expect(c.enabledModules({}), [
        CategoryModule.identify,
        CategoryModule.health,
      ]);
      expect(
        c.enabledModules({'q_bool': true}),
        contains(CategoryModule.authenticity),
      );
      expect(
        c.enabledModules({'q_bool': false}),
        isNot(contains(CategoryModule.authenticity)),
      );
    });
  });

  group('Validator danh mục báo lỗi tiếng Việt', () {
    test('id danh mục trùng', () {
      expectBad(
        catalogJson([validCategoryJson(), validCategoryJson()]),
        'Trùng id danh mục "c1"',
      );
    });

    test('module không tồn tại', () {
      final c = deepCopy(validCategoryJson());
      c['modules'] = ['identify', 'khong_co'];
      expectBad(catalogJson([c]), 'Module "khong_co"');
    });

    test('không có ô bắt buộc', () {
      final c = deepCopy(validCategoryJson());
      for (final s in c['slots']! as List) {
        (s as Map)['required'] = false;
      }
      expectBad(catalogJson([c]), 'ít nhất một ô ảnh bắt buộc');
    });

    test('id ô ảnh trùng', () {
      final c = deepCopy(validCategoryJson());
      (c['slots']! as List).add({
        'id': 's1',
        'title': 'Trùng',
        'required': false,
      });
      expectBad(catalogJson([c]), 'Trùng id ô ảnh "s1"');
    });

    test('câu hỏi choice không có options', () {
      final c = deepCopy(validCategoryJson());
      (c['questions']! as List)[0] = {
        'id': 'q',
        'label': 'x',
        'type': 'choice',
      };
      expectBad(catalogJson([c]), 'phải có danh sách lựa chọn');
    });

    test('kiểu câu hỏi lạ', () {
      final c = deepCopy(validCategoryJson());
      (c['questions']! as List)[0] = {
        'id': 'q',
        'label': 'x',
        'type': 'slider',
      };
      expectBad(catalogJson([c]), 'Kiểu câu hỏi "slider"');
    });

    test('enablesModule không tồn tại', () {
      final c = deepCopy(validCategoryJson());
      ((c['questions']! as List)[3] as Map)['enablesModule'] = 'khong_co';
      expectBad(catalogJson([c]), 'Module "khong_co"');
    });

    test('enablesModule không nằm trong optionalModules', () {
      final c = deepCopy(validCategoryJson());
      ((c['questions']! as List)[3] as Map)['enablesModule'] = 'price';
      expectBad(catalogJson([c]), 'optionalModules');
    });

    test('enablesModule trên câu hỏi không phải bool', () {
      final c = deepCopy(validCategoryJson());
      ((c['questions']! as List)[0] as Map)['enablesModule'] = 'authenticity';
      expectBad(catalogJson([c]), 'chỉ dùng cho câu hỏi bool');
    });

    test('thiếu module identify', () {
      final c = deepCopy(validCategoryJson());
      c['modules'] = ['health'];
      expectBad(catalogJson([c]), '"identify"');
    });

    test('sai kiểu dữ liệu và rỗng', () {
      expectBad('không phải object', 'phải là một đối tượng');
      expectBad({'version': 1, 'categories': 'x'}, '"categories"');
      expectBad({'version': 1, 'categories': <Object?>[]}, 'đang trống');
      final c = deepCopy(validCategoryJson());
      c['name'] = 5;
      expectBad(catalogJson([c]), '"name"');
    });
  });

  group('CategoryRepository', () {
    test('JSON hỏng → lỗi tiếng Việt', () async {
      final repo = CategoryRepository(() async => '{không phải json');
      await expectLater(repo.load(), throwsA(isA<DataFormatException>()));
    });

    test('lưu tạm kết quả sau lần đọc đầu', () async {
      var calls = 0;
      final repo = CategoryRepository(() async {
        calls++;
        return jsonEncode(catalogJson([validCategoryJson()]));
      });
      final a = await repo.load();
      final b = await repo.load();
      expect(identical(a, b), isTrue);
      expect(calls, 1);
    });
  });

  group('assets/categories/categories.json thật', () {
    late CategoryCatalog catalog;

    setUpAll(() async {
      final text = await File('assets/categories/categories.json')
          .readAsString();
      catalog = await CategoryRepository(() async => text).load();
    });

    List<String> ids(Iterable<dynamic> xs) => [
      for (final x in xs) x.id as String,
    ];

    test('đủ 4 danh mục', () {
      expect(ids(catalog.categories), ['plant', 'animal', 'clothing', 'other']);
    });

    test('plant đúng PLAN §3.3', () {
      final c = catalog.byId('plant')!;
      expect(c.modules.map((m) => m.name), ['identify', 'health', 'care']);
      expect(ids(c.slots), [
        'whole',
        'leaf_top',
        'problem',
        'leaf_bottom',
        'stem',
        'soil',
        'roots',
      ]);
      expect(ids(c.requiredSlots), ['whole', 'leaf_top']);
      expect(c.questions.length, 6);
    });

    test('animal đúng PLAN §3.3', () {
      final c = catalog.byId('animal')!;
      expect(ids(c.slots), [
        'whole',
        'face',
        'problem',
        'skin',
        'waste',
        'habitat',
      ]);
      expect(ids(c.requiredSlots), ['whole', 'face']);
      final species = c.questions.firstWhere((q) => q.id == 'species');
      expect(species.options.length, 8);
      final symptoms = c.questions.firstWhere((q) => q.id == 'symptoms');
      expect(symptoms.type, QuestionType.multi);
      expect(symptoms.options, containsAll(['Khó thở', 'Chảy máu']));
    });

    test('clothing: module tuỳ chọn và câu hỏi bật module', () {
      final c = catalog.byId('clothing')!;
      expect(c.modules.map((m) => m.name), ['identify', 'condition', 'care']);
      expect(c.optionalModules.map((m) => m.name), ['authenticity', 'price']);
      expect(ids(c.slots).length, 7);
      expect(ids(c.requiredSlots), ['front', 'brand_tag', 'care_label']);
      final auth = c.questions.firstWhere(
        (q) => q.enablesModule == CategoryModule.authenticity,
      );
      final price = c.questions.firstWhere(
        (q) => q.enablesModule == CategoryModule.price,
      );
      expect(auth.type, QuestionType.bool);
      expect(price.type, QuestionType.bool);
    });

    test('other: 3 ô, 1 câu hỏi chữ', () {
      final c = catalog.byId('other')!;
      expect(ids(c.slots), ['overview', 'close1', 'close2']);
      expect(ids(c.requiredSlots), ['overview']);
      expect(c.questions.single.type, QuestionType.text);
    });

    test('mọi ô ảnh có mẹo chụp và mọi danh mục có aiHints', () {
      for (final c in catalog.categories) {
        expect(c.aiHints, isNotEmpty, reason: c.id);
        for (final s in c.slots) {
          expect(s.tip, isNotEmpty, reason: '${c.id}/${s.id}');
        }
      }
    });
  });
}
