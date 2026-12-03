import 'package:cooking_app/data/cooking_session_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

void main() {
  late FakeClock clock;
  late SharedPreferences prefs;
  late CookingSessionRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    clock = FakeClock(DateTime(2026, 12, 3, 18));
    repo = CookingSessionRepository(prefs, clock);
  });

  test('chưa có phiên -> null', () => expect(repo.load(), isNull));

  test('lưu rồi đọc lại', () async {
    await repo.save(recipeId: 'builtin-a', stepIndex: 2, servings: 6);
    final s = repo.load()!;
    expect(s.recipeId, 'builtin-a');
    expect(s.stepIndex, 2);
    expect(s.servings, 6);
    expect(s.updatedAtMs, clock.nowMs());
  });

  test('quá 12 giờ thì không còn hiệu lực', () async {
    await repo.save(recipeId: 'a', stepIndex: 0, servings: 4);
    clock.advance(const Duration(hours: 11, minutes: 59));
    expect(repo.load(), isNotNull);
    clock.advance(const Duration(minutes: 2));
    expect(repo.load(), isNull);
  });

  test('clear xoá phiên', () async {
    await repo.save(recipeId: 'a', stepIndex: 0, servings: 4);
    await repo.clear();
    expect(repo.load(), isNull);
  });

  test('dữ liệu hỏng không ném lỗi', () async {
    for (final bad in [
      'không phải json',
      '[]',
      '{"recipeId": 1}',
      '{"recipeId":"a","stepIndex":-1,"servings":4,"updatedAtMs":1}',
    ]) {
      await prefs.setString(CookingSessionRepository.prefsKey, bad);
      expect(repo.load(), isNull, reason: bad);
    }
  });
}
