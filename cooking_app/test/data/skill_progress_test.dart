import 'dart:io';

import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/data/skill_repository.dart';
import 'package:cooking_app/data/skill_service.dart';
import 'package:cooking_app/models/skill.dart';
import 'package:cooking_app/models/skill_validator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

void main() {
  sqfliteFfiInit();

  final assetText = File('assets/data/skills_vi.json').readAsStringSync();

  late AppDatabase db;
  late FakeClock clock;
  late SharedPreferences prefs;
  late RecipeRepository recipes;
  late SkillRepository repo;
  late SkillService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    clock = FakeClock(DateTime(2026, 12, 3, 18));
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    recipes = RecipeRepository(db, clock);
    repo = SkillRepository(db, clock);
    service = SkillService(
      repository: repo,
      prefs: prefs,
      loadAsset: () async => assetText,
    );
  });

  tearDown(() => db.close());

  Future<void> logAt(String recipeId, DateTime at) =>
      db.db.insert('cooking_logs', {
        'recipe_id': recipeId,
        'cooked_at_ms': at.millisecondsSinceEpoch,
        'servings': 4,
      });

  group('hoàn thành thủ công / bỏ đánh dấu', () {
    test(
      'chưa có tiến độ → rỗng; complete manual ghi đúng thời điểm',
      () async {
        expect(await repo.all(), isEmpty);
        expect(
          await repo.complete('banh-khong-can-lo', SkillMethod.manual),
          isTrue,
        );
        final p = (await repo.all())['banh-khong-can-lo']!;
        expect(p.method, SkillMethod.manual);
        expect(p.completedAtMs, clock.nowMs());
      },
    );

    test('đánh dấu lần hai không ghi đè bản ghi cũ', () async {
      await repo.complete('nau-com', SkillMethod.manual);
      clock.advance(const Duration(hours: 2));
      expect(await repo.complete('nau-com', SkillMethod.cooked), isFalse);
      final p = (await repo.all())['nau-com']!;
      expect(p.method, SkillMethod.manual);
      expect(p.completedAtMs, lessThan(clock.nowMs()));
    });

    test(
      'bỏ đánh dấu xoá dòng; bỏ kỹ năng chưa xong không lỗi; làm lại được',
      () async {
        await repo.complete('nau-com', SkillMethod.manual);
        await repo.uncomplete('nau-com');
        expect(await repo.all(), isEmpty);
        await repo.uncomplete('khong-ton-tai');
        expect(await repo.complete('nau-com', SkillMethod.manual), isTrue);
        expect(await repo.all(), hasLength(1));
      },
    );
  });

  group('tự hoàn thành khi nấu món thực hành', () {
    test('ghi log món thực hành → hoàn thành kỹ năng method=cooked', () async {
      await recipes.logCooked(recipeId: 'builtin-com-trang', servings: 4);
      final done = await service.onCooked('builtin-com-trang');
      expect(done.map((s) => s.id), ['nau-com']);
      final p = (await repo.all())['nau-com']!;
      expect(p.method, SkillMethod.cooked);
      expect(p.completedAtMs, clock.nowMs());
    });

    test('nấu lần nữa không báo hoàn thành lại', () async {
      await service.onCooked('builtin-com-trang');
      expect(await service.onCooked('builtin-com-trang'), isEmpty);
      expect(await repo.all(), hasLength(1));
    });

    test('một món thuộc nhiều kỹ năng → hoàn thành tất cả', () async {
      final done = await service.onCooked('builtin-bo-xao-hanh-tay');
      expect(done.map((s) => s.id).toSet(), {'xao-thit-mem', 'mon-a-don-gian'});
    });

    test('món không phải thực hành (món người dùng, bản nháp AI đã lưu, id lạ) → không có gì', () async {
      expect(await service.onCooked('ai-123'), isEmpty);
      expect(await service.onCooked('user-1'), isEmpty);
      expect(await service.onCooked('builtin-test'), isEmpty);
      expect(await repo.all(), isEmpty);
    });

    test('kỹ năng đã tự đánh dấu thì nấu không ghi đè; bỏ đánh dấu rồi nấu lại thì hoàn thành lại', () async {
      await repo.complete('nau-com', SkillMethod.manual);
      expect(await service.onCooked('builtin-com-trang'), isEmpty);
      expect((await repo.all())['nau-com']!.method, SkillMethod.manual);
      await repo.uncomplete('nau-com');
      expect(
        (await service.onCooked('builtin-com-trang')).single.id,
        'nau-com',
      );
    });

    test(
      '"Bánh không cần lò" không có món thực hành nên chỉ hoàn thành thủ công',
      () async {
        final content = await service.content();
        expect(
          content.skillById('banh-khong-can-lo')!.practiceRecipeIds,
          isEmpty,
        );
        expect(content.skills.where((s) => s.isTheoryOnly), hasLength(1));
      },
    );
  });

  group('backfill từ cooking_logs cũ', () {
    test('món thực hành đã nấu trước đó → hoàn thành với thời điểm sớm nhất', () async {
      await logAt('builtin-com-trang', DateTime(2026, 11, 20, 12));
      await logAt('builtin-com-trang', DateTime(2026, 11, 10, 12)); // sớm nhất
      await logAt('builtin-thit-luoc', DateTime(2026, 11, 25));
      await logAt('builtin-trung-luoc', DateTime(2026, 11, 22));
      await logAt('ai-77', DateTime(2026, 11, 1)); // món người dùng: bỏ qua

      expect(await service.backfill(), 2); // nau-com + luoc
      final all = await repo.all();
      expect(all.keys.toSet(), {'nau-com', 'luoc'});
      expect(
        all['nau-com']!.completedAtMs,
        DateTime(2026, 11, 10, 12).millisecondsSinceEpoch,
      );
      // "luoc" có 2 món thực hành đã nấu: lấy lần sớm nhất (trứng luộc 22/11).
      expect(
        all['luoc']!.completedAtMs,
        DateTime(2026, 11, 22).millisecondsSinceEpoch,
      );
      expect(all.values.every((p) => p.method == SkillMethod.cooked), isTrue);
    });

    test('idempotent: chạy lại không thêm, không đổi thời điểm, không ghi đè thủ công', () async {
      await logAt('builtin-com-trang', DateTime(2026, 11, 10));
      await repo.complete('so-che-thit-ca', SkillMethod.manual, atMs: 7);
      await logAt('builtin-ca-kho-to', DateTime(2026, 11, 12));
      expect(await service.backfill(), 1);
      final first = await repo.all();
      expect(await service.backfill(), 0);
      final second = await repo.all();
      expect(second.length, first.length);
      for (final k in first.keys) {
        expect(second[k]!.completedAtMs, first[k]!.completedAtMs);
        expect(second[k]!.method, first[k]!.method);
      }
      expect(second['so-che-thit-ca']!.method, SkillMethod.manual);
      expect(second['so-che-thit-ca']!.completedAtMs, 7);
    });

    test('backfillOnce chỉ chạy 1 lần (cờ trong prefs)', () async {
      await logAt('builtin-com-trang', DateTime(2026, 11, 10));
      expect(await service.backfillOnce(), isTrue);
      expect((await repo.all()).keys, ['nau-com']);
      expect(prefs.getBool(SkillService.backfillPrefsKey), isTrue);

      // Log mới xuất hiện sau đó + người dùng bỏ đánh dấu: lần mở sau không bù lại.
      await repo.uncomplete('nau-com');
      expect(await service.backfillOnce(), isFalse);
      expect(await repo.all(), isEmpty);
    });

    test('không có log nào → không tạo gì, vẫn đặt cờ', () async {
      expect(await service.backfillOnce(), isTrue);
      expect(await repo.all(), isEmpty);
      expect(prefs.getBool(SkillService.backfillPrefsKey), isTrue);
    });
  });

  group('SkillService.content', () {
    test(
      'nạp 1 lần và cache; file hỏng ném lỗi tiếng Việt, không cache lỗi',
      () async {
        var calls = 0;
        var text = 'không phải json';
        final s = SkillService(
          repository: repo,
          prefs: prefs,
          loadAsset: () async {
            calls++;
            return text;
          },
        );
        await expectLater(s.content(), throwsA(isA<SkillFormatException>()));
        await expectLater(
          s.onCooked('builtin-com-trang'),
          throwsA(isA<SkillFormatException>()),
        );
        text = assetText;
        final c = await s.content();
        expect(c.skills, hasLength(17));
        await s.content();
        expect(calls, 3); // 2 lần hỏng + 1 lần thành công rồi cache
      },
    );

    test(
      'backfillOnce khi nội dung hỏng không đặt cờ (lần sau thử lại)',
      () async {
        final s = SkillService(
          repository: repo,
          prefs: prefs,
          loadAsset: () async => '[]',
        );
        await expectLater(
          s.backfillOnce(),
          throwsA(isA<SkillFormatException>()),
        );
        expect(prefs.getBool(SkillService.backfillPrefsKey), isNull);
      },
    );
  });
}
