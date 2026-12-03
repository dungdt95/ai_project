import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cooking_app/core/ai/ai_settings.dart';
import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/core/services/backup_file_picker.dart';
import 'package:cooking_app/core/services/journal_photo_store.dart';
import 'package:cooking_app/core/utils/grocery_category.dart';
import 'package:cooking_app/core/utils/pantry_logic.dart';
import 'package:cooking_app/data/backup_service.dart';
import 'package:cooking_app/data/journal_repository.dart';
import 'package:cooking_app/data/pantry_repository.dart';
import 'package:cooking_app/data/pantry_service.dart';
import 'package:cooking_app/data/profile_repository.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/models/backup_data.dart';
import 'package:cooking_app/models/family_profile.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

const _secretKey = 'AIzaSyFAKE-SECRET-KEY-0123456789';

/// Một "máy": DB riêng (file tạm), prefs riêng, thông báo giả, thư mục ảnh riêng.
class _Device {
  _Device._(this.dir, this.db, this.prefs, this.clock);

  final Directory dir;
  final AppDatabase db;
  final SharedPreferences prefs;
  final FakeClock clock;
  final notifications = FakeNotifications();
  final keys = MemoryKeyStore(_secretKey);

  static Future<_Device> create(String name, {DateTime? now}) async {
    final dir = Directory.systemTemp.createTempSync('bepnha_$name');
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, 'test.db'),
    );
    final d = _Device._(
      dir,
      db,
      prefs,
      FakeClock(now ?? DateTime(2026, 12, 3, 18, 5)),
    );
    await d.recipes.syncBuiltin([
      testRecipe(id: 'builtin-a', title: 'Thịt kho'),
      testRecipe(id: 'builtin-b', title: 'Canh chua'),
    ]);
    return d;
  }

  late final recipes = RecipeRepository(db, clock);
  late final photos = FileJournalPhotoStore(dir, compress: (b) async => b);
  late final pantry = PantryService(
    repo: PantryRepository(db),
    notifications: notifications,
    prefs: prefs,
    clock: clock,
  );
  late final backup = BackupService(
    db: db,
    recipes: recipes,
    profile: ProfileRepository(prefs),
    settings: AiSettingsStore(prefs),
    pantry: pantry,
    photos: photos,
    clock: clock,
  );

  /// Dữ liệu người dùng mẫu ("máy cũ").
  Future<void> seedUserData() async {
    await recipes.save(
      testRecipe(
        id: 'ai-1',
        title: 'Gà kho gừng',
        overrides: {'source': 'ai_saved'},
      ),
    );
    await recipes.save(
      testRecipe(
        id: 'user-1',
        title: 'Bún riêu nhà làm',
        overrides: {
          'source': 'user_custom',
          'sourceUrl': 'https://monngon.vn/bun-rieu',
        },
      ),
    );
    await recipes.setFavorite('builtin-a', true);
    await recipes.setFavorite('ai-1', true);
    await pantry.add(
      name: 'Cá lóc',
      quantity: 2,
      unit: 'con',
      expiresAtMs: expiryMsFromDays(3, clock.now()),
    );
    await pantry.add(name: 'Gạo', category: GroceryCategory.kho);
    await db.db.insert('meal_plan_entries', {
      'id': 'mp-1',
      'date': '2026-12-04',
      'meal': 'dinner',
      'recipe_id': 'builtin-a',
      'servings': 4,
      'created_at_ms': 1,
    });
    await db.db.insert('shopping_items', {
      'id': 'sh-1',
      'name': 'Hành lá',
      'name_key': 'hanh la',
      'quantity': 50.0,
      'unit': 'g + vừa đủ',
      'category': 'rau_cu',
      'checked': 1,
      'source': 'plan',
      'created_at_ms': 2,
    });
    final logId = await recipes.logCooked(recipeId: 'builtin-a', servings: 4);
    await JournalRepository(db).saveDetails(
      logId,
      photoPath: 'journal/$logId.jpg',
      rating: 5,
      note: 'bớt đường',
      aiFeedback: 'Đẹp',
    );
    await ProfileRepository(prefs)
        .save(const FamilyProfile(defaultServings: 6, allergies: ['tôm']));
    await AiSettingsStore(prefs)
        .save(const AiSettings(model: 'gemini-2.5-flash'));
  }

  Future<List<Map<String, Object?>>> rows(String table) async =>
      db.db.query(table, orderBy: table == 'recipes' ? 'id' : null);

  Future<void> dispose() async {
    await db.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

/// Ảnh chụp toàn bộ dữ liệu người dùng để so sánh trước/sau.
Future<Map<String, Object?>> _snapshot(_Device d) async => {
  for (final t in [
    'recipes',
    'pantry_items',
    'meal_plan_entries',
    'shopping_items',
    'cooking_logs',
  ])
    t: await d.rows(t),
  'profile': d.prefs.getString(ProfileRepository.prefsKey),
  'ai': d.prefs.getString(AiSettingsStore.prefsKey),
};

Map<String, Object?> _decode(String s) => jsonDecode(s) as Map<String, Object?>;

void main() {
  sqfliteFfiInit();

  late _Device old;
  late _Device fresh;

  setUp(() async {
    fresh = await _Device.create('fresh');
    old = await _Device.create(
      'old',
    ); // prefs của "old" là bản đang dùng sau cùng
    await old.seedUserData();
  });

  tearDown(() async {
    await old.dispose();
    await fresh.dispose();
  });

  group('xuất', () {
    test(
      'tên file bepnha-backup-YYYYMMDD-HHmm.json theo giờ địa phương',
      () async {
        final f = await old.backup.export();
        expect(f.fileName, 'bepnha-backup-20261203-1805.json');
        expect(
          BackupService.fileName(DateTime(2027, 1, 2, 3, 4)),
          'bepnha-backup-20270102-0304.json',
        );
      },
    );

    test('KHÔNG chứa API key (key đang lưu trong secure storage)', () async {
      expect(await old.keys.read(), _secretKey);
      final f = await old.backup.export();
      expect(f.content, isNot(contains(_secretKey)));
      expect(f.content, isNot(contains('AIza')));
      for (final needle in [
        'apiKey',
        'api_key',
        'x-goog',
        'secret',
        'SECRET',
      ]) {
        expect(f.content, isNot(contains(needle)), reason: needle);
      }
      // Cả khi key vô tình nằm trong shared_preferences cạnh dữ liệu khác.
      await old.prefs.setString('ai_key_cache', _secretKey);
      expect((await old.backup.export()).content, isNot(contains(_secretKey)));
    });

    test('đủ các phần, đúng quy tắc: chỉ món ai_saved + user_custom, không ảnh, không notification_id', () async {
      final m = _decode((await old.backup.export()).content);
      expect(m.keys.toSet(), {
        'formatVersion',
        'exportedAtMs',
        'recipes',
        'favorites',
        'pantry',
        'mealPlan',
        'shopping',
        'cookingLogs',
        'skillProgress',
        'familyProfile',
        'aiModel',
      });
      expect(m['formatVersion'], 2);
      expect(m['exportedAtMs'], old.clock.nowMs());
      final recipes = (m['recipes']! as List).cast<Map<String, Object?>>();
      expect(recipes.map((r) => r['id']).toSet(), {'ai-1', 'user-1'});
      expect(
        recipes.firstWhere((r) => r['id'] == 'user-1')['sourceUrl'],
        'https://monngon.vn/bun-rieu',
      );
      expect(m['favorites'], ['ai-1', 'builtin-a']);
      final pantry = (m['pantry']! as List).cast<Map<String, Object?>>();
      expect(pantry, hasLength(2));
      expect(pantry.every((r) => r['notification_id'] == null), isTrue);
      expect(((m['shopping']! as List).single as Map)['unit'], 'g + vừa đủ');
      final log = (m['cookingLogs']! as List).single as Map;
      expect(log['rating'], 5);
      expect(log['note'], 'bớt đường');
      expect(log.containsKey('photo_path'), isFalse);
      expect(log.containsKey('photoPath'), isFalse);
      expect(jsonEncode(log), isNot(contains('journal/')));
      expect((m['familyProfile']! as Map)['allergies'], ['tôm']);
      expect(m['aiModel'], 'gemini-2.5-flash');
    });

    test('dữ liệu trống vẫn xuất được và đọc lại được', () async {
      final f = await fresh.backup.export();
      final data = BackupData.decode(f.content);
      expect(data.recipes, isEmpty);
      expect(data.pantry, isEmpty);
    });
  });

  group('khôi phục sang máy mới', () {
    test(
      'Thay thế: dữ liệu đủ, yêu thích theo id, thông báo hạn dùng đặt lại',
      () async {
        final data = BackupData.decode((await old.backup.export()).content);
        expect(old.notifications.scheduled, isNotEmpty); // máy cũ có nhắc

        final r = await fresh.backup.restore(data, RestoreMode.replace);
        expect(r.recipes, 2);
        expect(r.pantry, 2);
        expect(r.mealPlan, 1);
        expect(r.shopping, 1);
        expect(r.cookingLogs, 1);

        final ai = await fresh.recipes.getById('ai-1');
        expect(ai!.title, 'Gà kho gừng');
        expect(ai.source, RecipeSource.aiSaved);
        expect(ai.isFavorite, isTrue);
        final user = await fresh.recipes.getById('user-1');
        expect(user!.sourceUrl, 'https://monngon.vn/bun-rieu');
        expect(user.isFavorite, isFalse);
        expect((await fresh.recipes.getById('builtin-a'))!.isFavorite, isTrue);
        expect((await fresh.recipes.getById('builtin-b'))!.isFavorite, isFalse);
        expect(await fresh.recipes.favoriteIds(), ['ai-1', 'builtin-a']);

        final shop = (await fresh.rows('shopping_items')).single;
        expect(shop['unit'], 'g + vừa đủ');
        expect(shop['checked'], 1);
        final log = (await fresh.rows('cooking_logs')).single;
        expect(log['rating'], 5);
        expect(log['photo_path'], isNull);
        expect(log['ai_feedback'], 'Đẹp');

        // Nhắc hạn dùng được đặt lại trên máy mới (không dùng id của máy cũ).
        final pantry = await fresh.pantry.list();
        final withExpiry = pantry.firstWhere((i) => i.name == 'Cá lóc');
        expect(withExpiry.notificationId, isNotNull);
        expect(fresh.notifications.scheduled.keys, [withExpiry.notificationId]);
        expect(
          pantry.firstWhere((i) => i.name == 'Gạo').notificationId,
          isNull,
        );

        expect(ProfileRepository(fresh.prefs).load().allergies, ['tôm']);
        expect(ProfileRepository(fresh.prefs).load().defaultServings, 6);
        expect(AiSettingsStore(fresh.prefs).load().model, 'gemini-2.5-flash');
      },
    );

    test(
      'tắt nhắc hạn dùng ở máy mới thì khôi phục không đặt thông báo',
      () async {
        await fresh.pantry.setRemindersEnabled(false);
        final data = BackupData.decode((await old.backup.export()).content);
        await fresh.backup.restore(data, RestoreMode.replace);
        expect(fresh.notifications.scheduled, isEmpty);
      },
    );

    test('khôi phục hai lần ở chế độ Gộp không nhân đôi dữ liệu', () async {
      final data = BackupData.decode((await old.backup.export()).content);
      final first = await fresh.backup.restore(data, RestoreMode.merge);
      final second = await fresh.backup.restore(data, RestoreMode.merge);
      expect(first.skipped, 0);
      expect(
        second.recipes +
            second.pantry +
            second.mealPlan +
            second.shopping +
            second.cookingLogs,
        0,
      );
      expect(second.skipped, 7);
      expect(await fresh.rows('pantry_items'), hasLength(2));
      expect(await fresh.rows('cooking_logs'), hasLength(1));
      expect(await fresh.rows('shopping_items'), hasLength(1));
    });
  });

  group('Gộp vào dữ liệu có sẵn', () {
    test('bỏ qua id đã có, giữ dữ liệu hiện tại, yêu thích chỉ thêm, hồ sơ không đổi', () async {
      // Máy mới đã có dữ liệu riêng, trùng id 'ai-1' & 'pantry' khác nhau.
      await fresh.recipes.save(
        testRecipe(
          id: 'ai-1',
          title: 'BẢN CỤC BỘ',
          overrides: {'source': 'ai_saved'},
        ),
      );
      await fresh.recipes.save(
        testRecipe(
          id: 'user-local',
          title: 'Món riêng',
          overrides: {'source': 'user_custom'},
        ),
      );
      await fresh.recipes.setFavorite('builtin-b', true);
      await ProfileRepository(fresh.prefs)
          .save(const FamilyProfile(defaultServings: 2));
      await fresh.db.db.insert('shopping_items', {
        'id': 'sh-1',
        'name': 'Dòng cục bộ',
        'name_key': 'dong cuc bo',
        'unit': '',
        'category': 'khac',
        'checked': 0,
        'source': 'manual',
        'created_at_ms': 9,
      });

      final data = BackupData.decode((await old.backup.export()).content);
      final r = await fresh.backup.restore(data, RestoreMode.merge);

      expect(r.recipes, 1); // chỉ user-1; ai-1 trùng id
      expect((await fresh.recipes.getById('ai-1'))!.title, 'BẢN CỤC BỘ');
      expect(await fresh.recipes.getById('user-local'), isNotNull);
      expect(await fresh.recipes.getById('user-1'), isNotNull);
      // Yêu thích: giữ builtin-b cục bộ, thêm builtin-a & ai-1 theo danh sách.
      expect(await fresh.recipes.favoriteIds(), [
        'ai-1',
        'builtin-a',
        'builtin-b',
      ]);
      final shop = await fresh.rows('shopping_items');
      expect(
        shop.single['name'],
        'Dòng cục bộ',
      ); // sh-1 trùng id → giữ bản cục bộ
      expect(ProfileRepository(fresh.prefs).load().defaultServings, 2);
      expect(r.skipped, greaterThanOrEqualTo(2));
    });

    test(
      'món người dùng trùng id với món có sẵn không ghi đè món có sẵn',
      () async {
        final raw = _decode((await old.backup.export()).content);
        final evil = recipeJson(
          id: 'builtin-a',
          title: 'GIẢ MẠO',
          overrides: {'source': 'ai_saved'},
        );
        (raw['recipes']! as List).add(evil);
        final data = BackupData.decode(jsonEncode(raw));
        await fresh.backup.restore(data, RestoreMode.replace);
        expect((await fresh.recipes.getById('builtin-a'))!.title, 'Thịt kho');
        expect(
          (await fresh.recipes.getById('builtin-a'))!.source,
          RecipeSource.builtin,
        );
      },
    );
  });

  group('Thay thế', () {
    test('xoá dữ liệu người dùng cũ, hủy nhắc cũ, xoá ảnh cũ, không đụng món có sẵn', () async {
      // "fresh" có dữ liệu riêng cần bị thay thế.
      await fresh.recipes.save(
        testRecipe(id: 'ai-local', overrides: {'source': 'ai_saved'}),
      );
      await fresh.recipes.setFavorite('builtin-b', true);
      await fresh.pantry.add(
        name: 'Rau muống',
        expiresAtMs: expiryMsFromDays(2, fresh.clock.now()),
      );
      final oldNotifId = (await fresh.pantry.list()).single.notificationId!;
      final logId = await fresh.recipes.logCooked(
        recipeId: 'builtin-b',
        servings: 2,
      );
      await fresh.photos.save(logId, Uint8List.fromList(utf8.encode('x')));
      final photoFile = fresh.photos.resolve('journal/$logId.jpg')!;
      await JournalRepository(fresh.db).saveDetails(
        logId,
        photoPath: 'journal/$logId.jpg',
        rating: 3,
        note: '',
        aiFeedback: null,
      );
      expect(photoFile.existsSync(), isTrue);

      final data = BackupData.decode((await old.backup.export()).content);
      await fresh.backup.restore(data, RestoreMode.replace);

      expect(await fresh.recipes.getById('ai-local'), isNull);
      expect(await fresh.recipes.getById('builtin-b'), isNotNull);
      expect((await fresh.recipes.getById('builtin-b'))!.isFavorite, isFalse);
      expect(fresh.notifications.cancelled, contains(oldNotifId));
      expect((await fresh.pantry.list()).map((i) => i.name).toSet(), {
        'Cá lóc',
        'Gạo',
      });
      expect((await fresh.rows('cooking_logs')).map((r) => r['recipe_id']), [
        'builtin-a',
      ]);
      expect(photoFile.existsSync(), isFalse);
    });

    test('file không có hồ sơ / model thì giữ hồ sơ hiện tại', () async {
      final raw = _decode((await old.backup.export()).content)
        ..remove('familyProfile')
        ..remove('aiModel');
      await ProfileRepository(fresh.prefs)
          .save(const FamilyProfile(defaultServings: 3));
      await fresh.backup.restore(
        BackupData.decode(jsonEncode(raw)),
        RestoreMode.replace,
      );
      expect(ProfileRepository(fresh.prefs).load().defaultServings, 3);
    });
  });

  group('transaction & rollback', () {
    Future<void> failOnInsert(_Device d, String table) => d.db.db.execute(
      "CREATE TRIGGER boom_$table BEFORE INSERT ON $table "
      "BEGIN SELECT RAISE(ABORT, 'đĩa hỏng giữa chừng'); END",
    );

    test('Thay thế: lỗi giữa chừng → rollback, dữ liệu cũ nguyên vẹn', () async {
      // Máy mới có dữ liệu thật trước khi khôi phục.
      await fresh.seedUserData();
      await fresh.recipes.save(
        testRecipe(id: 'ai-local', overrides: {'source': 'ai_saved'}),
      );
      await fresh.recipes.setFavorite('ai-local', true);
      final before = await _snapshot(fresh);
      final cancelledBefore = List.of(fresh.notifications.cancelled);
      final scheduledBefore = fresh.notifications.scheduled.keys.toList();

      final data = BackupData.decode((await old.backup.export()).content);
      // Lỗi xảy ra SAU khi đã xoá toàn bộ và đã chèn recipes, pantry, thực đơn.
      await failOnInsert(fresh, 'shopping_items');
      await expectLater(
        fresh.backup.restore(data, RestoreMode.replace),
        throwsA(isA<RestoreFailedException>()),
      );

      expect(await _snapshot(fresh), before);
      expect(await fresh.recipes.getById('ai-local'), isNotNull);
      expect(await fresh.recipes.favoriteIds(), contains('ai-local'));
      // Phần ngoài DB cũng không bị đụng: ảnh, thông báo, hồ sơ.
      expect(fresh.notifications.cancelled, cancelledBefore);
      expect(fresh.notifications.scheduled.keys.toList(), scheduledBefore);
      expect(ProfileRepository(fresh.prefs).load().defaultServings, 6);
    });

    test('Gộp: lỗi giữa chừng → rollback phần đã chèn', () async {
      final before = await _snapshot(fresh);
      final data = BackupData.decode((await old.backup.export()).content);
      await failOnInsert(fresh, 'cooking_logs'); // bước cuối cùng
      await expectLater(
        fresh.backup.restore(data, RestoreMode.merge),
        throwsA(isA<RestoreFailedException>()),
      );
      expect(await _snapshot(fresh), before);
      expect(await fresh.recipes.getById('ai-1'), isNull);
      expect(await fresh.pantry.list(), isEmpty);
    });

    test('lỗi báo thông điệp tiếng Việt, nói rõ dữ liệu cũ còn nguyên', () {
      expect(const RestoreFailedException().message, contains('giữ nguyên'));
    });
  });

  group('file không hợp lệ → thông báo tiếng Việt, không ghi gì', () {
    String err(String raw) {
      try {
        BackupData.decode(raw);
      } on BackupFormatException catch (e) {
        return e.message;
      }
      fail('phải ném BackupFormatException');
    }

    test('JSON sai / rỗng / không phải đối tượng', () {
      expect(err('{khong phai json'), contains('không phải JSON hợp lệ'));
      expect(err(''), contains('không phải JSON hợp lệ'));
      expect(err('[1,2,3]'), contains('không phải file sao lưu'));
      expect(err('"abc"'), contains('không phải file sao lưu'));
    });

    test('thiếu hoặc sai formatVersion', () {
      expect(err('{}'), contains('formatVersion'));
      expect(err('{"formatVersion":"1"}'), contains('formatVersion'));
      final m = err('{"formatVersion":3}');
      expect(m, contains('phiên bản 3'));
      expect(m, contains('cập nhật app'));
      expect(err('{"formatVersion":0}'), contains('phiên bản 0'));
    });

    test('quá 20 MB bị từ chối (cả khi chỉ biết kích thước)', () async {
      expect(BackupData.maxBytes, 20 * 1024 * 1024);
      expect(err('x' * (BackupData.maxBytes + 1)), contains('20 MB'));
      var read = false;
      final big = PickedBackup(
        name: 'to.json',
        sizeBytes: BackupData.maxBytes + 1,
        readText: () async {
          read = true;
          return '';
        },
      );
      await expectLater(
        old.backup.load(big),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'm',
            contains('20 MB'),
          ),
        ),
      );
      expect(read, isFalse, reason: 'phải từ chối trước khi đọc nội dung');
    });

    test('file không phải UTF-8 → báo lỗi', () async {
      final bad = PickedBackup(
        name: 'a.json',
        sizeBytes: 10,
        readText: () async => throw const FormatException('bad utf8'),
      );
      await expectLater(
        old.backup.load(bad),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('công thức hỏng: nói rõ món thứ mấy', () {
      final raw = _decode('{"formatVersion":1,"recipes":[]}');
      raw['recipes'] = [
        recipeJson(id: 'user-ok', overrides: {'source': 'user_custom'}),
        recipeJson(
          id: 'user-bad',
          overrides: {'source': 'user_custom', 'steps': []},
        ),
      ];
      final m = err(jsonEncode(raw));
      expect(m, contains('Món thứ 2'));
      expect(m, contains('bước'));
    });

    test('mục không phải danh sách / dòng sai kiểu', () {
      expect(err('{"formatVersion":1,"pantry":"x"}'), contains('"pantry"'));
      expect(err('{"formatVersion":1,"recipes":{}}'), contains('"recipes"'));
      expect(
        err('{"formatVersion":1,"pantry":[{"id":1}]}'),
        contains('tủ lạnh'),
      );
      expect(err('{"formatVersion":1,"mealPlan":[5]}'), contains('thực đơn'));
      expect(err('{"formatVersion":1,"shopping":[{}]}'), contains('đi chợ'));
      expect(
        err('{"formatVersion":1,"cookingLogs":[{"recipeId":"a"}]}'),
        contains('nhật ký'),
      );
    });

    test('mục thiếu hoàn toàn và trường thừa không gây lỗi', () {
      final d = BackupData.decode('{"formatVersion":1,"khac":123}');
      expect(d.recipes, isEmpty);
      expect(d.familyProfile, isNull);
      expect(d.aiModel, isNull);
    });

    test(
      'món source builtin trong file bị bỏ qua, không thể thay món có sẵn',
      () {
        final raw = {
          'formatVersion': 1,
          'recipes': [
            recipeJson(id: 'builtin-x', overrides: {'source': 'builtin'}),
          ],
        };
        expect(BackupData.decode(jsonEncode(raw)).recipes, isEmpty);
      },
    );

    test('file hỏng không làm thay đổi DB (chưa tới bước ghi)', () async {
      final before = await _snapshot(fresh);
      await expectLater(
        fresh.backup.load(
          PickedBackup(
            name: 'a.json',
            sizeBytes: 5,
            readText: () async => '{"formatVersion":9}',
          ),
        ),
        throwsA(isA<BackupFormatException>()),
      );
      expect(await _snapshot(fresh), before);
    });
  });

  group('trùng lặp trong file', () {
    test('id trùng trong cùng file chỉ chèn một lần', () async {
      final raw = _decode((await old.backup.export()).content);
      (raw['pantry']! as List).add((raw['pantry']! as List).first);
      (raw['shopping']! as List).add((raw['shopping']! as List).first);
      final data = BackupData.decode(jsonEncode(raw));
      final r = await fresh.backup.restore(data, RestoreMode.replace);
      expect(r.pantry, 2);
      expect(r.shopping, 1);
      expect(r.skipped, 2);
    });
  });
}
