import 'dart:convert';

import 'package:appraisal_app/core/ai/schema_builder.dart';
import 'package:appraisal_app/models/category.dart';
import 'package:appraisal_app/models/identify_result.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

IdentifyResult identifyWith({List<CategoryModule> modules = const []}) =>
    IdentifyResult(
      isAnalyzable: true,
      categoryId: 'x',
      name: 'n',
      identifyConfidence: 80,
      suggestedModules: modules,
    );

Set<String> props(Map<String, Object?> schema) =>
    ((schema['properties']! as Map).keys).cast<String>().toSet();

void main() {
  late CategoryCatalog catalog;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final text = await rootBundle.loadString(
      'assets/categories/categories.json',
    );
    catalog = CategoryCatalog.fromJson(jsonDecode(text));
  });

  Map<String, Object?> analysisFor(
    String id, {
    Map<String, Object?> answers = const {},
    IdentifyResult? identify,
  }) {
    final modules = SchemaBuilder.modulesFor(
      category: catalog.byId(id)!,
      answers: answers,
      identify: identify ?? identifyWith(),
    );
    return SchemaBuilder.analysis(modules: modules);
  }

  const common = {'summary', 'confidence', 'missingInfo', 'recommendations'};

  test('plant: health + care, không có condition/authenticity', () {
    final s = analysisFor('plant');
    expect(props(s), {...common, 'health', 'care'});
    expect(s['required'], containsAll(['summary', 'confidence', 'health']));
  });

  test('animal: health + care', () {
    expect(props(analysisFor('animal')), {...common, 'health', 'care'});
  });

  test('clothing tắt authenticity mặc định: condition + care', () {
    expect(props(analysisFor('clothing')), {...common, 'condition', 'care'});
  });

  test('clothing bật authenticity theo câu trả lời; price bị bỏ qua (M3)', () {
    final s = analysisFor(
      'clothing',
      answers: {'check_authenticity': true, 'want_price': true},
    );
    expect(props(s), {...common, 'condition', 'authenticity', 'care'});
    expect(jsonEncode(s), isNot(contains('"price"')));
  });

  test('other: theo suggestedModules hợp lệ', () {
    final s = analysisFor(
      'other',
      identify: identifyWith(
        modules: [CategoryModule.authenticity, CategoryModule.condition],
      ),
    );
    expect(props(s), {...common, 'condition', 'authenticity'});
  });

  test('other: suggestedModules rỗng → mặc định care', () {
    expect(props(analysisFor('other')), {...common, 'care'});
  });

  test(
    'other: module không thuộc optionalModules (identify/price) bị loại',
    () {
      final modules = SchemaBuilder.modulesFor(
        category: catalog.byId('other')!,
        answers: const {},
        identify: identifyWith(
          modules: [CategoryModule.identify, CategoryModule.price],
        ),
      );
      expect(modules, [CategoryModule.care]);
    },
  );

  test('mỗi module khai báo required cho trường chính', () {
    final s = analysisFor('clothing', answers: {'check_authenticity': true});
    final p = s['properties']! as Map;
    expect((p['condition'] as Map)['required'], contains('grade'));
    expect((p['authenticity'] as Map)['required'], contains('verdict'));
    expect((p['care'] as Map)['required'], contains('tips'));
    final h = (analysisFor('plant')['properties']! as Map)['health'] as Map;
    expect(h['required'], containsAll(['status', 'urgency', 'issues']));
  });

  test('identify: suggestedModules là enum, categoryId theo danh sách', () {
    final s = SchemaBuilder.identify(categoryIds: ['plant', 'other']);
    final p = s['properties']! as Map;
    final items = (p['suggestedModules'] as Map)['items'] as Map;
    expect(items['enum'], ['health', 'condition', 'authenticity', 'care']);
    expect((p['categoryId'] as Map)['enum'], ['plant', 'other']);
    expect(s['required'], containsAll(['isAnalyzable', 'name', 'categoryId']));
  });
}
