import 'dart:convert';
import 'dart:io';

import 'package:cooking_app/core/ai/ai_settings.dart';
import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/core/services/backup_file_picker.dart';
import 'package:cooking_app/core/services/journal_photo_store.dart';
import 'package:cooking_app/data/backup_service.dart';
import 'package:cooking_app/data/pantry_repository.dart';
import 'package:cooking_app/data/pantry_service.dart';
import 'package:cooking_app/data/profile_repository.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/data/skill_repository.dart';
import 'package:cooking_app/data/skill_service.dart';
import 'package:cooking_app/models/backup_data.dart';
import 'package:cooking_app/models/skill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

/// Một "máy" gọn: DB in-memory + dịch vụ sao lưu + kho tiến độ học.
class _Device {
  _Device._(this.dir, this.db, this.prefs, this.clock);

  final Directory dir;
  final AppDatabase db;
  final SharedPreferences prefs;
  final FakeClock clock;

  static Future<_Device> create() async {
    final dir = Directory.systemTemp.createTempSync('bepnha_bk_skill');
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, 'test.db'),
    );
    return _Device._(dir, db, prefs, FakeClock(DateTime(2026, 12, 3, 18)));
  }

  late final skills = SkillRepository(db, clock);
  late final recipes = RecipeRepository(db, clock);
  late final backup = BackupService(
    db: db,
    recipes: recipes,
    profile: ProfileRepository(prefs),
    settings: AiSettingsStore(prefs),
    pantry: PantryService(
      repo: PantryRepository(db),
      notifications: FakeNotifications(),
      prefs: prefs,
      clock: clock,
    ),
    photos: FileJournalPhotoStore(dir, compress: (b) async => b),
    clock: clock,
  );

  Future<void> dispose() async {
    await db.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

Map<String, Object?> _decode(String s) => jsonDecode(s) as Map<String, Object?>;

String _err(String raw) {
  try {
    BackupData.decode(raw);
  } on BackupFormatException catch (e) {
    return e.message;
  }
  fail('Đáng lẽ phải ném BackupFormatException');
}

void main() {
  sqfliteFfiInit();

  late _Device old;
  late _Device fresh;

  setUp(() async {
    old = await _Device.create();
    fresh = await _Device.create();
    await old.skills.complete('nau-com', SkillMethod.cooked, atMs: 1000);
    await old.skills.complete(
      'banh-khong-can-lo',
      SkillMethod.manual,
      atMs: 2000,
    );
    await old.recipes.logCooked(recipeId: 'builtin-com-trang', servings: 4);
  });

  tearDown(() async {
    await old.dispose();
    await fresh.dispose();
  });

  test('xuất formatVersion 2 có skillProgress đúng nội dung', () async {
    expect(BackupData.formatVersion, 2);
    final m = _decode((await old.backup.export()).content);
    expect(m['formatVersion'], 2);
    final list = (m['skillProgress']! as List).cast<Map<String, Object?>>();
    expect(list, [
      {
        'skillId': 'banh-khong-can-lo',
        'completedAtMs': 2000,
        'method': 'manual',
      },
      {'skillId': 'nau-com', 'completedAtMs': 1000, 'method': 'cooked'},
    ]);
  });

  test('khôi phục (Thay thế) sang máy mới: tiến độ học giống hệt', () async {
    final data = BackupData.decode((await old.backup.export()).content);
    await fresh.skills.complete('canh-chua', SkillMethod.manual, atMs: 5);
    final r = await fresh.backup.restore(data, RestoreMode.replace);
    expect(r.skillProgress, 2);
    final got = await fresh.skills.all();
    expect(got.keys.toSet(), {
      'nau-com',
      'banh-khong-can-lo',
    }); // canh-chua bị thay
    expect(got['nau-com']!.completedAtMs, 1000);
    expect(got['nau-com']!.method, SkillMethod.cooked);
    expect(got['banh-khong-can-lo']!.method, SkillMethod.manual);
  });

  test(
    'Gộp: giữ tiến độ sẵn có, chỉ thêm kỹ năng chưa có, đếm mục bỏ qua',
    () async {
      final data = BackupData.decode((await old.backup.export()).content);
      await fresh.skills.complete('nau-com', SkillMethod.manual, atMs: 99);
      await fresh.skills.complete('canh-chua', SkillMethod.manual, atMs: 5);
      final r = await fresh.backup.restore(data, RestoreMode.merge);
      expect(r.skillProgress, 1); // chỉ banh-khong-can-lo là mới
      expect(r.skipped, greaterThanOrEqualTo(1));
      final got = await fresh.skills.all();
      expect(got.keys.toSet(), {'nau-com', 'banh-khong-can-lo', 'canh-chua'});
      expect(got['nau-com']!.method, SkillMethod.manual); // không bị ghi đè
      expect(got['nau-com']!.completedAtMs, 99);
    },
  );

  test(
    'khôi phục lại file đã khôi phục: không nhân đôi (idempotent)',
    () async {
      final data = BackupData.decode((await old.backup.export()).content);
      await fresh.backup.restore(data, RestoreMode.merge);
      final second = await fresh.backup.restore(data, RestoreMode.merge);
      expect(second.skillProgress, 0);
      expect(await fresh.skills.all(), hasLength(2));
    },
  );

  group('đọc file formatVersion 1', () {
    test('file tối thiểu v1 đọc được, không có tiến độ học', () {
      final d = BackupData.decode('{"formatVersion":1}');
      expect(d.skillProgress, isEmpty);
      expect(d.cookingLogs, isEmpty);
    });

    test('file v1 đầy đủ (xuất từ bản cũ, không có skillProgress) khôi phục bình thường', () async {
      final m = _decode((await old.backup.export()).content)
        ..['formatVersion'] = 1
        ..remove('skillProgress');
      final data = BackupData.decode(jsonEncode(m));
      expect(data.skillProgress, isEmpty);
      expect(data.cookingLogs, hasLength(1));

      await fresh.skills.complete('canh-chua', SkillMethod.manual, atMs: 5);
      final r = await fresh.backup.restore(data, RestoreMode.replace);
      expect(r.cookingLogs, 1);
      expect(r.skillProgress, 0);
      expect(await fresh.skills.all(), isEmpty); // Thay thế xoá tiến độ cũ

      // Bù tiến độ từ lịch sử nấu vừa khôi phục (như sau khi khôi phục trong app).
      final service = SkillService(
        repository: fresh.skills,
        prefs: fresh.prefs,
        loadAsset: () async =>
            File('assets/data/skills_vi.json').readAsStringSync(),
      );
      expect(await service.backfill(), 1);
      expect((await fresh.skills.all()).keys, ['nau-com']);
    });
  });

  group('file không hợp lệ', () {
    test('phiên bản lạ bị từ chối, báo rõ app đọc được 1 và 2', () {
      final m = _err('{"formatVersion":3}');
      expect(m, contains('phiên bản 3'));
      expect(m, contains('1 và 2'));
      expect(m, contains('cập nhật app'));
      expect(_err('{"formatVersion":0}'), contains('phiên bản 0'));
    });

    test('skillProgress sai kiểu hoặc dòng hỏng → thông báo tiếng Việt', () {
      expect(
        _err('{"formatVersion":2,"skillProgress":"x"}'),
        contains('"skillProgress"'),
      );
      expect(
        _err(
          '{"formatVersion":2,"skillProgress":[{"skillId":"a","completedAtMs":1,"method":"lạ"}]}',
        ),
        contains('tiến độ học'),
      );
      expect(
        _err('{"formatVersion":2,"skillProgress":[5]}'),
        contains('dòng thứ 1'),
      );
    });

    test('file hỏng không làm đổi tiến độ trên máy', () async {
      await expectLater(
        fresh.backup.load(
          PickedBackup(
            name: 'a.json',
            sizeBytes: 40,
            readText: () async => '{"formatVersion":2,"skillProgress":[1]}',
          ),
        ),
        throwsA(isA<BackupFormatException>()),
      );
      expect(await fresh.skills.all(), isEmpty);
    });
  });
}
