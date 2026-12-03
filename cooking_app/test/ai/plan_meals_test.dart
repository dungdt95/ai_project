import 'dart:convert';

import 'package:cooking_app/core/ai/ai_settings.dart';
import 'package:cooking_app/core/ai/gemini_client.dart';
import 'package:cooking_app/core/utils/meal_time.dart';
import 'package:cooking_app/data/recipe_ai_service.dart';
import 'package:cooking_app/models/family_profile.dart';
import 'package:cooking_app/models/meal_plan_ai.dart';
import 'package:cooking_app/models/recipe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

Future<({RecipeAiService service, FakeAdapter adapter})> make(
  List<FakeReply> replies, {
  String? key = 'SECRET-KEY',
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final adapter = FakeAdapter(replies);
  return (
    service: RecipeAiService(
      client: fakeGeminiClient(adapter),
      keys: MemoryKeyStore(key),
      settings: AiSettingsStore(prefs),
      clock: FakeClock(DateTime(2026, 12, 3)),
    ),
    adapter: adapter,
  );
}

final library = [
  for (var i = 1; i <= 6; i++) testRecipe(id: 'r$i', title: 'Món $i'),
];

String planJson(List<Map<String, Object?>> plan) => jsonEncode({'plan': plan});

Map<String, Object?> s(String date, String meal, String id) => {
  'date': date,
  'meal': meal,
  'recipeId': id,
  'reason': 'hợp',
};

Future<MealPlanFilterResult> run(
  RecipeAiService service, {
  List<Recipe>? lib,
}) => service.planMeals(
  library: lib ?? library,
  start: DateTime(2026, 12, 3),
  days: 2,
  meals: {MealType.lunch, MealType.dinner},
  note: 'ít dầu mỡ',
  profile: const FamilyProfile(allergies: ['tôm']),
  pantryNames: ['Trứng'],
  expiringNames: ['Cà chua'],
);

void main() {
  test(
    'gửi danh mục rút gọn (không có nguyên liệu/bước), key ở header',
    () async {
      final t = await make([
        FakeReply.text(
          planJson([
            s('2026-12-03', 'lunch', 'r1'),
            s('2026-12-03', 'dinner', 'r2'),
            s('2026-12-04', 'lunch', 'r3'),
            s('2026-12-04', 'dinner', 'r4'),
          ]),
        ),
      ]);
      await run(t.service);
      final req = t.adapter.requests.single;
      expect(req.headers['x-goog-api-key'], 'SECRET-KEY');
      expect(req.uri.toString(), isNot(contains('SECRET-KEY')));
      final sent = t.adapter.bodies.single! as Map<String, Object?>;
      final body = jsonEncode(sent);
      final prompt = jsonEncode(
        ((sent['contents']! as List).single as Map)['parts'],
      );
      expect(prompt, contains(r'\"id\":\"r1\"'));
      expect(body, contains('totalMinutes'));
      expect(body, isNot(contains('Luộc trứng')));
      expect(body, isNot(contains('instruction')));
      expect(body, isNot(contains('Trứng vịt')));
      expect(body, contains('ít dầu mỡ'));
      expect(body, contains('tôm'));
      expect(body, contains('2026-12-03'));
      expect(body, contains('Cà chua'));
    },
  );

  test('lọc id lạ và trả kết quả đã lọc', () async {
    final t = await make([
      FakeReply.text(
        planJson([
          s('2026-12-03', 'lunch', 'r1'),
          s('2026-12-03', 'dinner', 'khong-co'),
          s('2026-12-03', 'dinner', 'r2'),
          s('2026-12-04', 'lunch', 'r3'),
          s('2026-12-09', 'lunch', 'r3'),
        ]),
      ),
    ]);
    final res = await t.service.planMeals(
      library: library,
      start: DateTime(2026, 12, 3),
      days: 2,
      meals: {MealType.lunch, MealType.dinner},
      profile: const FamilyProfile(),
    );
    expect(res.picks.length, 3);
    expect(res.dropped, 2);
  });

  test('JSON hỏng → retry đúng 1 lần rồi thành công', () async {
    final t = await make([
      FakeReply.text('không phải json'),
      FakeReply.text(
        planJson([
          s('2026-12-03', 'lunch', 'r1'),
          s('2026-12-03', 'dinner', 'r2'),
        ]),
      ),
    ]);
    final res = await t.service.planMeals(
      library: library,
      start: DateTime(2026, 12, 3),
      days: 1,
      meals: {MealType.lunch, MealType.dinner},
      profile: const FamilyProfile(),
    );
    expect(t.adapter.requests.length, 2);
    expect(res.picks.length, 2);
  });

  test('thư viện < 5 món → báo lỗi thân thiện, không gọi mạng', () async {
    final t = await make([FakeReply.text('{}')]);
    await expectLater(
      t.service.planMeals(
        library: library.take(4).toList(),
        start: DateTime(2026, 12, 3),
        days: 2,
        meals: {MealType.lunch},
        profile: const FamilyProfile(),
      ),
      throwsA(
        isA<AiException>().having(
          (e) => e.message,
          'message',
          contains('dưới 5 món'),
        ),
      ),
    );
    expect(t.adapter.requests, isEmpty);
  });

  test('AI trả < 50% ô hợp lệ → AiException', () async {
    final t = await make([
      FakeReply.text(
        planJson([
          s('2026-12-03', 'lunch', 'r1'),
          s('2026-12-03', 'dinner', 'ma-la'),
          s('2026-12-04', 'lunch', 'ma-la-2'),
        ]),
      ),
    ]);
    await expectLater(run(t.service), throwsA(isA<AiException>()));
  });

  test(
    'chưa có key → MissingApiKeyException; không chọn bữa → AiException',
    () async {
      final t = await make([FakeReply.text('{}')], key: null);
      await expectLater(run(t.service), throwsA(isA<MissingApiKeyException>()));
      final t2 = await make([FakeReply.text('{}')]);
      await expectLater(
        t2.service.planMeals(
          library: library,
          start: DateTime(2026, 12, 3),
          days: 2,
          meals: {},
          profile: const FamilyProfile(),
        ),
        throwsA(isA<AiException>()),
      );
      expect(t2.adapter.requests, isEmpty);
    },
  );
}
