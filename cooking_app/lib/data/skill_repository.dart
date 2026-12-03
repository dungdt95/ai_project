import 'package:sqflite/sqflite.dart';

import '../core/database/app_database.dart';
import '../core/utils/clock.dart';
import '../models/skill.dart';

/// Đọc/ghi tiến độ học trên bảng `skill_progress` (PLAN_PHASE3 §3).
class SkillRepository {
  SkillRepository(this._appDb, this._clock);

  final AppDatabase _appDb;
  final Clock _clock;

  Database get _db => _appDb.db;

  /// Mọi kỹ năng đã hoàn thành, theo skill_id.
  Future<Map<String, SkillProgress>> all() async {
    final rows = await _db.query('skill_progress');
    final out = <String, SkillProgress>{};
    for (final r in rows) {
      final p = SkillProgress.fromRow(r);
      if (p != null) out[p.skillId] = p;
    }
    return out;
  }

  /// Đánh dấu hoàn thành; false nếu kỹ năng đã xong từ trước (giữ nguyên bản ghi cũ).
  Future<bool> complete(String skillId, SkillMethod method, {int? atMs}) async {
    return _db.transaction((txn) async {
      final existing = await txn.query(
        'skill_progress',
        columns: ['skill_id'],
        where: 'skill_id = ?',
        whereArgs: [skillId],
        limit: 1,
      );
      if (existing.isNotEmpty) return false;
      await txn.insert(
        'skill_progress',
        SkillProgress(
          skillId: skillId,
          completedAtMs: atMs ?? _clock.nowMs(),
          method: method,
        ).toRow(),
      );
      return true;
    });
  }

  /// "Đánh dấu chưa xong": xoá dòng tiến độ.
  Future<void> uncomplete(String skillId) =>
      _db.delete('skill_progress', where: 'skill_id = ?', whereArgs: [skillId]);

  /// Vừa nấu [recipeId]: hoàn thành (method `cooked`) các kỹ năng chưa xong có món
  /// này làm món thực hành. Trả danh sách kỹ năng mới hoàn thành.
  Future<List<Skill>> completeForRecipe(
    SkillContent content,
    String recipeId,
  ) async {
    final done = <Skill>[];
    for (final skill in content.skillsForRecipe(recipeId)) {
      if (await complete(skill.id, SkillMethod.cooked)) done.add(skill);
    }
    return done;
  }

  /// Hoàn thành các kỹ năng theo lịch sử nấu cũ (thời điểm = lần nấu sớm nhất của
  /// một món thực hành). Idempotent: kỹ năng đã xong không bị ghi đè. Trả số kỹ
  /// năng mới được đánh dấu.
  Future<int> backfill(SkillContent content) async {
    final rows = await _db.rawQuery(
      'SELECT recipe_id, MIN(cooked_at_ms) AS first_ms '
      'FROM cooking_logs GROUP BY recipe_id',
    );
    final firstCooked = <String, int>{
      for (final r in rows)
        if (r['recipe_id'] case final String id)
          if (r['first_ms'] case final int ms) id: ms,
    };
    var added = 0;
    for (final skill in content.skills) {
      int? first;
      for (final id in skill.practiceRecipeIds) {
        final ms = firstCooked[id];
        if (ms != null && (first == null || ms < first)) first = ms;
      }
      if (first == null) continue;
      if (await complete(skill.id, SkillMethod.cooked, atMs: first)) added++;
    }
    return added;
  }

  /// Chèn khi khôi phục (trong transaction của người gọi); false nếu đã có.
  Future<bool> insertIfAbsent(Transaction txn, SkillProgress p) async {
    final existing = await txn.query(
      'skill_progress',
      columns: ['skill_id'],
      where: 'skill_id = ?',
      whereArgs: [p.skillId],
      limit: 1,
    );
    if (existing.isNotEmpty) return false;
    await txn.insert('skill_progress', p.toRow());
    return true;
  }
}
