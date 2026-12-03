import 'dart:convert';

import 'package:cooking_app/core/ai/ai_settings.dart';
import 'package:cooking_app/data/profile_repository.dart';
import 'package:cooking_app/models/allergen_check.dart';
import 'package:cooking_app/models/family_profile.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

void main() {
  group('findAllergenConflicts', () {
    final recipe = testRecipe(
      overrides: {
        'ingredients': [
          {'name': 'Tôm sú', 'quantity': 200, 'unit': 'g'},
          {'name': 'Đậu phộng rang', 'quantity': 30, 'unit': 'g'},
          {'name': 'Trứng', 'quantity': 2, 'unit': 'quả'},
        ],
      },
    );

    test('khớp có dấu và không dấu, không phân biệt hoa thường', () {
      for (final a in ['tôm', 'TOM', 'Tom']) {
        final r = findAllergenConflicts(recipe, FamilyProfile(allergies: [a]));
        expect(r, ['Tôm sú'], reason: a);
      }
      expect(
        findAllergenConflicts(
          recipe,
          const FamilyProfile(dislikes: ['dau phong']),
        ),
        ['Đậu phộng rang'],
      );
    });

    test('gộp dị ứng + không ăn, giữ thứ tự nguyên liệu', () {
      expect(
        findAllergenConflicts(
          recipe,
          const FamilyProfile(allergies: ['đậu phộng'], dislikes: ['tôm']),
        ),
        ['Tôm sú', 'Đậu phộng rang'],
      );
    });

    test('không trùng / hồ sơ rỗng / chuỗi rỗng -> không cảnh báo', () {
      expect(findAllergenConflicts(recipe, const FamilyProfile()), isEmpty);
      expect(
        findAllergenConflicts(
          recipe,
          const FamilyProfile(allergies: ['cua', '  ']),
        ),
        isEmpty,
      );
    });
  });

  group('FamilyProfile', () {
    test('ghi rồi đọc lại đủ trường', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = ProfileRepository(await SharedPreferences.getInstance());
      const p = FamilyProfile(
        defaultServings: 6,
        region: RecipeRegion.bac,
        allergies: ['tôm'],
        dislikes: ['hành'],
        hasKids: true,
        hasElderly: true,
        dietNote: 'ăn nhạt',
      );
      await repo.save(p);
      final back = repo.load();
      expect(back.toJson(), p.toJson());
      expect(back.forbiddenIngredients, ['tôm', 'hành']);
    });

    test('chưa có dữ liệu -> mặc định 4 người', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = ProfileRepository(await SharedPreferences.getInstance());
      expect(repo.load().defaultServings, 4);
    });

    test('JSON hỏng / sai kiểu -> mặc định, không ném lỗi', () async {
      SharedPreferences.setMockInitialValues({
        ProfileRepository.prefsKey: '{không phải json',
      });
      final repo = ProfileRepository(await SharedPreferences.getInstance());
      expect(repo.load().defaultServings, 4);

      final p = FamilyProfile.fromJson({
        'defaultServings': 99,
        'region': 'xyz',
        'allergies': 'tôm',
        'dislikes': [1, 'hành', 'hành', ' '],
        'hasKids': 'yes',
      });
      expect(p.defaultServings, 12);
      expect(p.region, RecipeRegion.chung);
      expect(p.allergies, isEmpty);
      expect(p.dislikes, ['hành']);
      expect(p.hasKids, isFalse);
      expect(FamilyProfile.fromJson([1]).defaultServings, 4);
    });
  });

  group('AiSettings', () {
    test('ghi/đọc model; mặc định khi chưa có', () async {
      SharedPreferences.setMockInitialValues({});
      final store = AiSettingsStore(await SharedPreferences.getInstance());
      expect(store.load().model, AiSettings.defaultModel);
      await store.save(const AiSettings(model: 'gemini-x'));
      expect(store.load().model, 'gemini-x');
    });

    test('dữ liệu hỏng -> mặc định', () async {
      for (final raw in [
        'xxx',
        '[]',
        jsonEncode({'model': 5}),
        jsonEncode({'model': ' '}),
      ]) {
        SharedPreferences.setMockInitialValues({AiSettingsStore.prefsKey: raw});
        final store = AiSettingsStore(await SharedPreferences.getInstance());
        expect(store.load().model, AiSettings.defaultModel, reason: raw);
      }
    });

    test('API key không nằm trong shared_preferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await AiSettingsStore(prefs).save(const AiSettings(model: 'm'));
      for (final k in prefs.getKeys()) {
        expect(prefs.get(k).toString().toLowerCase(), isNot(contains('key')));
      }
    });
  });
}
