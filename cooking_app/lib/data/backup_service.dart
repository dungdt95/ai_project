import 'package:sqflite/sqflite.dart';

import '../core/ai/ai_settings.dart';
import '../core/database/app_database.dart';
import '../core/services/backup_file_picker.dart';
import '../core/services/journal_photo_store.dart';
import '../core/utils/clock.dart';
import '../models/backup_data.dart';
import '../models/meal_plan_entry.dart';
import '../models/pantry_item.dart';
import '../models/recipe_enums.dart';
import '../models/shopping_item.dart';
import '../models/skill.dart';
import 'pantry_service.dart';
import 'profile_repository.dart';
import 'recipe_repository.dart';
import 'stats_settings_store.dart';

enum RestoreMode {
  /// Giữ dữ liệu hiện có, chỉ thêm những gì chưa có (theo id).
  merge,

  /// Xoá toàn bộ dữ liệu người dùng rồi thay bằng nội dung file.
  replace,
}

/// File sao lưu đã tạo, sẵn sàng chia sẻ.
class BackupExport {
  const BackupExport({required this.fileName, required this.content});

  final String fileName;
  final String content;
}

class RestoreResult {
  const RestoreResult({
    this.recipes = 0,
    this.pantry = 0,
    this.mealPlan = 0,
    this.shopping = 0,
    this.cookingLogs = 0,
    this.skillProgress = 0,
    this.skipped = 0,
  });

  final int recipes;
  final int pantry;
  final int mealPlan;
  final int shopping;
  final int cookingLogs;
  final int skillProgress;

  /// Số mục bỏ qua vì đã có sẵn (chế độ Gộp).
  final int skipped;
}

/// Lỗi trong lúc khôi phục (DB đã rollback, dữ liệu cũ nguyên vẹn).
class RestoreFailedException implements Exception {
  const RestoreFailedException();

  String get message =>
      'Không khôi phục được dữ liệu. Dữ liệu hiện tại vẫn được giữ nguyên.';

  @override
  String toString() => message;
}

/// Sao lưu / khôi phục dữ liệu người dùng (PLAN_PHASE2 §5.3). Không phụ thuộc
/// kho khoá API nên file xuất không thể chứa API key (DEV_RULES §10.5).
class BackupService {
  BackupService({
    required this._db,
    required this._recipes,
    required this._profile,
    required this._settings,
    required this._pantry,
    required this._photos,
    required this._clock,
    this._statsSettings,
  });

  final AppDatabase _db;
  final RecipeRepository _recipes;
  final ProfileRepository _profile;
  final AiSettingsStore _settings;
  final PantryService _pantry;
  final JournalPhotoStore _photos;
  final Clock _clock;
  final StatsSettingsStore? _statsSettings;

  Database get _raw => _db.db;

  static String fileName(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'bepnha-backup-${t.year}${two(t.month)}${two(t.day)}-'
        '${two(t.hour)}${two(t.minute)}.json';
  }

  Future<BackupExport> export() async {
    final recipes = [
      ...await _recipes.query(const RecipeQuery(source: RecipeSource.aiSaved)),
      ...await _recipes.query(
        const RecipeQuery(source: RecipeSource.userCustom),
      ),
    ];
    final logs = await _raw.query(
      'cooking_logs',
      orderBy: 'cooked_at_ms ASC, id ASC',
    );
    final data = BackupData(
      exportedAtMs: _clock.nowMs(),
      recipes: recipes,
      favorites: await _recipes.favoriteIds(),
      pantry: [
        for (final r in await _raw.query('pantry_items', orderBy: 'id'))
          ?PantryItem.fromRow(r),
      ],
      mealPlan: [
        for (final r in await _raw.query('meal_plan_entries', orderBy: 'id'))
          ?MealPlanEntry.fromRow(r),
      ],
      shopping: [
        for (final r in await _raw.query('shopping_items', orderBy: 'id'))
          ?ShoppingItem.fromRow(r),
      ],
      cookingLogs: [
        for (final r in logs)
          ?BackupLog.fromJson({
            'recipeId': r['recipe_id'],
            'cookedAtMs': r['cooked_at_ms'],
            'servings': r['servings'],
            'rating': r['rating'],
            'note': r['note'],
            'aiFeedback': r['ai_feedback'],
          }),
      ],
      skillProgress: [
        for (final r in await _raw.query('skill_progress', orderBy: 'skill_id'))
          ?SkillProgress.fromRow(r),
      ],
      familyProfile: _profile.load(),
      aiModel: _settings.load().model,
      statsSettings: _statsSettings?.load(),
    );
    return BackupExport(
      fileName: fileName(_clock.now()),
      content: data.encode(),
    );
  }

  /// Đọc file người dùng chọn: kiểm kích thước trước khi đọc, rồi kiểm định dạng.
  Future<BackupData> load(PickedBackup file) async {
    final size = file.sizeBytes;
    if (size != null) BackupData.checkSize(size);
    final String text;
    try {
      text = await file.readText();
    } on FormatException {
      throw const BackupFormatException(
        'File này không đọc được (không phải văn bản UTF-8). '
        'Hãy chọn file sao lưu bepnha-backup-….json.',
      );
    }
    return BackupData.decode(text);
  }

  /// Khôi phục trong MỘT transaction: lỗi giữa chừng → rollback, dữ liệu cũ nguyên vẹn.
  Future<RestoreResult> restore(BackupData data, RestoreMode mode) async {
    final replace = mode == RestoreMode.replace;
    final oldNotificationIds = <int>[
      for (final r in await _raw.query(
        'pantry_items',
        columns: ['notification_id'],
      ))
        if (r['notification_id'] case final int id) id,
    ];
    final oldPhotos = <String>[
      if (replace)
        for (final r in await _raw.query(
          'cooking_logs',
          columns: ['photo_path'],
        ))
          if (r['photo_path'] case final String p) p,
    ];

    final RestoreResult result;
    try {
      result = await _raw.transaction((txn) => _apply(txn, data, replace));
    } on DatabaseException {
      throw const RestoreFailedException();
    }

    // Sau khi DB đã chắc chắn: phần không nằm trong transaction.
    if (replace) {
      final profile = data.familyProfile;
      if (profile != null) await _profile.save(profile);
      final model = data.aiModel;
      if (model != null) await _settings.save(AiSettings(model: model));
      final stats = data.statsSettings;
      if (stats != null) await _statsSettings?.save(stats);
      for (final p in oldPhotos) {
        await _photos.delete(p);
      }
    }
    await _pantry.afterRestore(oldNotificationIds);
    return result;
  }

  Future<RestoreResult> _apply(
    Transaction txn,
    BackupData data,
    bool replace,
  ) async {
    if (replace) {
      await txn.delete(
        'recipes',
        where: 'source != ?',
        whereArgs: [RecipeSource.builtin.code],
      );
      await txn.update('recipes', {'is_favorite': 0});
      await txn.delete('pantry_items');
      await txn.delete('meal_plan_entries');
      await txn.delete('shopping_items');
      await txn.delete('cooking_logs');
      await txn.delete('skill_progress');
    }
    var skipped = 0;

    var recipes = 0;
    for (final r in data.recipes) {
      if (await _recipes.insertIfAbsent(txn, r)) {
        recipes++;
      } else {
        skipped++;
      }
    }
    // Yêu thích theo danh sách id; id không còn trong thư viện thì bỏ qua.
    for (final id in data.favorites) {
      await txn.update(
        'recipes',
        {'is_favorite': 1},
        where: 'id = ?',
        whereArgs: [id],
      );
    }

    Future<Set<String>> ids(String table, [String column = 'id']) async => {
      for (final r in await txn.query(table, columns: [column]))
        if (r[column] case final String id) id,
    };

    final pantryIds = await ids('pantry_items');
    var pantry = 0;
    for (final p in data.pantry) {
      if (!pantryIds.add(p.id)) {
        skipped++;
        continue;
      }
      // Id thông báo của máy cũ vô nghĩa ở đây; đặt lại sau khi khôi phục.
      await txn.insert(
        'pantry_items',
        p.copyWith(notificationId: null).toRow(),
      );
      pantry++;
    }

    final planIds = await ids('meal_plan_entries');
    var mealPlan = 0;
    for (final e in data.mealPlan) {
      if (!planIds.add(e.id)) {
        skipped++;
        continue;
      }
      await txn.insert('meal_plan_entries', e.toRow());
      mealPlan++;
    }

    final shoppingIds = await ids('shopping_items');
    var shopping = 0;
    for (final s in data.shopping) {
      if (!shoppingIds.add(s.id)) {
        skipped++;
        continue;
      }
      await txn.insert('shopping_items', s.toRow());
      shopping++;
    }

    var logs = 0;
    for (final l in data.cookingLogs) {
      final dup = await txn.query(
        'cooking_logs',
        columns: ['id'],
        where: 'recipe_id = ? AND cooked_at_ms = ?',
        whereArgs: [l.recipeId, l.cookedAtMs],
        limit: 1,
      );
      if (dup.isNotEmpty) {
        skipped++;
        continue;
      }
      await txn.insert('cooking_logs', {
        'recipe_id': l.recipeId,
        'cooked_at_ms': l.cookedAtMs,
        'servings': l.servings,
        'rating': l.rating,
        'note': l.note,
        'ai_feedback': l.aiFeedback,
      });
      logs++;
    }

    final skillIds = await ids('skill_progress', 'skill_id');
    var skills = 0;
    for (final p in data.skillProgress) {
      if (!skillIds.add(p.skillId)) {
        skipped++;
        continue;
      }
      await txn.insert('skill_progress', p.toRow());
      skills++;
    }

    return RestoreResult(
      recipes: recipes,
      pantry: pantry,
      mealPlan: mealPlan,
      shopping: shopping,
      cookingLogs: logs,
      skillProgress: skills,
      skipped: skipped,
    );
  }
}
