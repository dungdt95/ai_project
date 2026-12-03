import 'dart:convert';
import 'dart:typed_data';

import 'package:cooking_app/core/ai/ai_settings.dart';
import 'package:cooking_app/core/ai/gemini_client.dart';
import 'package:cooking_app/core/ai/prompts.dart';
import 'package:cooking_app/data/recipe_ai_service.dart';
import 'package:cooking_app/models/family_profile.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:cooking_app/models/recipe_format_exception.dart';
import 'package:cooking_app/models/scan_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

const _profile = FamilyProfile(
  defaultServings: 3,
  allergies: ['tôm'],
  dislikes: ['hành lá'],
  hasKids: true,
);

String _scanJson() => jsonEncode({
  'ingredients': ['Trứng', 'trứng', ' ', 'Cà chua', 5],
  'suggestions': [
    {
      'name': 'Trứng chiên cà',
      'reason': 'Nhanh',
      'totalMinutes': 15,
      'difficulty': 'easy',
    },
    {'name': '', 'reason': 'bỏ'},
    {
      'name': 'Canh cà',
      'reason': 'Mát',
      'totalMinutes': 'x',
      'difficulty': 'lạ',
    },
  ],
});

Future<({RecipeAiService service, FakeAdapter adapter, MemoryKeyStore keys})>
_make(List<FakeReply> replies, {String? key = 'K'}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final adapter = FakeAdapter(replies);
  final keys = MemoryKeyStore(key);
  return (
    service: RecipeAiService(
      client: fakeGeminiClient(adapter),
      keys: keys,
      settings: AiSettingsStore(prefs),
      clock: FakeClock(DateTime(2026, 12, 3)),
    ),
    adapter: adapter,
    keys: keys,
  );
}

void main() {
  group('ScanResult.fromJson', () {
    test('parse, bỏ rỗng/trùng, enum lạ -> mặc định', () {
      final r = ScanResult.fromJson(jsonDecode(_scanJson()));
      expect(r.ingredients, ['Trứng', 'Cà chua']);
      expect(r.suggestions.map((s) => s.name), ['Trứng chiên cà', 'Canh cà']);
      expect(r.suggestions.first.totalMinutes, 15);
      expect(r.suggestions.first.difficulty, Difficulty.easy);
      expect(r.suggestions.last.totalMinutes, 0);
      expect(r.suggestions.last.difficulty, Difficulty.medium);
    });

    test('tối đa 5 gợi ý', () {
      final r = ScanResult.fromJson({
        'ingredients': ['a'],
        'suggestions': [
          for (var i = 0; i < 8; i++) {'name': 'Món $i'},
        ],
      });
      expect(r.suggestions, hasLength(5));
    });

    test('cấu trúc sai -> RecipeFormatException', () {
      expect(
        () => ScanResult.fromJson('x'),
        throwsA(isA<RecipeFormatException>()),
      );
      expect(
        () => ScanResult.fromJson({'ingredients': 1}),
        throwsA(isA<RecipeFormatException>()),
      );
      expect(
        () => ScanResult.fromJson({'ingredients': [], 'suggestions': null}),
        throwsA(isA<RecipeFormatException>()),
      );
    });
  });

  group('prompt', () {
    test('chứa nguyên liệu cấm (dị ứng + không ăn) và hồ sơ', () {
      final p = AiPrompts.generateRecipe(
        dishName: 'Trứng chiên',
        ingredients: ['trứng'],
        servings: 3,
        profile: _profile,
        options: {QuickOption.forKids},
      );
      expect(p, contains('KHÔNG dùng các nguyên liệu: tôm, hành lá'));
      expect(p, contains('Có trẻ nhỏ'));
      expect(p, contains('Trứng chiên'));
      expect(p, contains(QuickOption.forKids.promptHint));
    });

    test('mọi tác vụ đều chèn hồ sơ + cấm', () {
      final recipe = testRecipe();
      for (final p in [
        AiPrompts.analyzeIngredients(
          hasImages: true,
          ingredients: [],
          profile: _profile,
        ),
        AiPrompts.askSos(
          recipe: recipe,
          stepIndex: 0,
          question: 'mặn quá',
          profile: _profile,
        ),
      ]) {
        expect(p, contains('tôm, hành lá'));
        expect(p, contains('HỒ SƠ GIA ĐÌNH'));
      }
    });

    test('không có cấm thì không có câu KHÔNG dùng', () {
      expect(
        AiPrompts.profileBlock(const FamilyProfile()),
        isNot(contains('KHÔNG dùng')),
      );
    });

    test('SOS có tên món, bước hiện tại, câu hỏi', () {
      final p = AiPrompts.askSos(
        recipe: testRecipe(),
        stepIndex: 0,
        question: 'mặn quá',
        profile: _profile,
      );
      expect(p, contains('Thịt kho trứng'));
      expect(p, contains('Đang ở bước 1/1'));
      expect(p, contains('mặn quá'));
      expect(p, contains('120 từ'));
    });
  });

  group('RecipeAiService', () {
    test('analyzeIngredients: parse + prompt chứa hồ sơ + ảnh gửi', () async {
      final t = await _make([FakeReply.text(_scanJson())]);
      final r = await t.service.analyzeIngredients(
        images: [
          Uint8List.fromList([9, 9]),
        ],
        profile: _profile,
      );
      expect(r.suggestions, hasLength(2));
      expect(jsonEncode(t.adapter.bodies.single), contains('tôm, hành lá'));
      expect(jsonEncode(t.adapter.bodies.single), contains('inline_data'));
    });

    test(
      'analyzeIngredients không ảnh (Gợi ý lại): không có inline_data',
      () async {
        final t = await _make([FakeReply.text(_scanJson())]);
        await t.service.analyzeIngredients(
          ingredients: ['trứng', 'cà chua'],
          profile: _profile,
        );
        final body = jsonEncode(t.adapter.bodies.single);
        expect(body, isNot(contains('inline_data')));
        expect(body, contains('trứng, cà chua'));
      },
    );

    test('quá 4 ảnh -> lỗi, không gọi mạng', () async {
      final t = await _make([FakeReply.text(_scanJson())]);
      await expectLater(
        t.service.analyzeIngredients(
          images: List.filled(5, Uint8List(1)),
          profile: _profile,
        ),
        throwsA(isA<AiException>()),
      );
      expect(t.adapter.requests, isEmpty);
    });

    test('không có key -> MissingApiKeyException', () async {
      final t = await _make([FakeReply.text('{}')], key: null);
      await expectLater(
        t.service.analyzeIngredients(ingredients: ['a'], profile: _profile),
        throwsA(isA<MissingApiKeyException>()),
      );
      expect(t.adapter.requests, isEmpty);
    });

    test(
      'generateRecipe: id draft-, source ai_saved, enum lạ -> mặc định',
      () async {
        final json = recipeJson(
          id: 'x',
          overrides: {'category': 'lạ', 'region': 'lạ', 'mealTypes': []},
        );
        final t = await _make([FakeReply.text(jsonEncode(json))]);
        final r = await t.service.generateRecipe(
          dishName: 'Thịt kho',
          ingredients: ['thịt'],
          servings: 4,
          profile: _profile,
        );
        expect(r.id, startsWith('draft-'));
        expect(r.source, RecipeSource.aiSaved);
        expect(r.category, RecipeCategory.khac);
        expect(r.region, RecipeRegion.chung);
        expect(r.createdAtMs, isPositive);
      },
    );

    test('generateRecipe: công thức không qua validator -> retry 1 lần rồi báo lỗi', () async {
      final bad = jsonEncode(recipeJson(overrides: {'steps': []}));
      final t = await _make([FakeReply.text(bad)]);
      await expectLater(
        t.service.generateRecipe(
          dishName: 'A',
          ingredients: [],
          servings: 4,
          profile: _profile,
        ),
        throwsA(isA<AiException>()),
      );
      expect(t.adapter.requests, hasLength(2));
    });

    test('generateRecipe: lần 2 hợp lệ -> thành công', () async {
      final t = await _make([
        FakeReply.text('rác'),
        FakeReply.text(jsonEncode(recipeJson())),
      ]);
      final r = await t.service.generateRecipe(
        dishName: 'A',
        ingredients: [],
        servings: 4,
        profile: _profile,
      );
      expect(r.title, 'Thịt kho trứng');
      expect(t.adapter.requests, hasLength(2));
    });

    test('askSos: trả text, kèm ảnh, câu hỏi rỗng bị từ chối', () async {
      final t = await _make([FakeReply.text('Thêm nước.')]);
      final a = await t.service.askSos(
        recipe: testRecipe(),
        stepIndex: 0,
        question: 'mặn',
        profile: _profile,
        image: Uint8List.fromList([1]),
      );
      expect(a, 'Thêm nước.');
      expect(jsonEncode(t.adapter.bodies.single), contains('inline_data'));
      await expectLater(
        t.service.askSos(
          recipe: testRecipe(),
          stepIndex: 0,
          question: '  ',
          profile: _profile,
        ),
        throwsA(isA<AiException>()),
      );
    });

    test(
      'askQuick: trả text, prompt có câu hỏi + hồ sơ + quy tắc an toàn',
      () async {
        final t = await _make([FakeReply.text('Dùng chanh.')]);
        final a = await t.service.askQuick(
          question: 'Thay giấm bằng gì?',
          profile: _profile,
        );
        expect(a, 'Dùng chanh.');
        final body = jsonEncode(t.adapter.bodies.single);
        expect(body, contains('Thay giấm bằng gì?'));
        expect(body, contains('HỒ SƠ GIA ĐÌNH'));
        expect(body, contains('tôm, hành lá'));
        expect(body, contains('120 từ'));
        expect(body, contains('chín kỹ'));
        expect(body, contains('mật ong'));
        expect(body, contains('chuyên gia y tế'));
        expect(t.adapter.requests.single.headers['x-goog-api-key'], 'K');
        expect(
          t.adapter.requests.single.uri.toString(),
          isNot(contains('key=')),
        );
      },
    );

    test('askQuick: câu hỏi rỗng, chưa có key, 401, trả lời rỗng', () async {
      final t = await _make([FakeReply.text('x')]);
      await expectLater(
        t.service.askQuick(question: '   ', profile: _profile),
        throwsA(isA<AiException>()),
      );
      expect(t.adapter.requests, isEmpty);

      final noKey = await _make([FakeReply.text('x')], key: null);
      await expectLater(
        noKey.service.askQuick(question: 'hỏi', profile: _profile),
        throwsA(isA<MissingApiKeyException>()),
      );

      final bad = await _make([const FakeReply(401, '{}')]);
      await expectLater(
        bad.service.askQuick(question: 'hỏi', profile: _profile),
        throwsA(isA<AiException>()),
      );

      final empty = await _make([FakeReply.text('')]);
      await expectLater(
        empty.service.askQuick(question: 'hỏi', profile: _profile),
        throwsA(isA<AiException>()),
      );
    });

    test('listModels dùng key truyền vào khi chưa lưu key', () async {
      final t = await _make([
        FakeReply(200, jsonEncode({'models': []})),
      ], key: null);
      await t.service.listModels(apiKey: 'TYPED');
      expect(t.adapter.requests.single.headers['x-goog-api-key'], 'TYPED');
    });
  });
}
