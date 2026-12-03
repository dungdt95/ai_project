import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../core/database/app_database.dart';
import '../core/utils/meal_time.dart';
import '../models/meal_plan_ai.dart';
import '../models/meal_plan_entry.dart';

/// Truy cập bảng `meal_plan_entries`.
class MealPlanRepository {
  MealPlanRepository(this._appDb);

  final AppDatabase _appDb;
  Database get _db => _appDb.db;

  /// Các món có ngày trong [from, to] (chuỗi 'YYYY-MM-DD', so sánh từ điển đúng thứ tự ngày).
  Future<List<MealPlanEntry>> listRange(String from, String to) async {
    final rows = await _db.query(
      'meal_plan_entries',
      where: 'date >= ? AND date <= ?',
      whereArgs: [from, to],
      orderBy: 'date, created_at_ms',
    );
    return [for (final r in rows) ?MealPlanEntry.fromRow(r)];
  }

  /// Ngày ('YYYY-MM-DD') của mọi ô thực đơn (huy hiệu "Người lên kế hoạch").
  Future<List<String>> allDates() async {
    final rows = await _db.query('meal_plan_entries', columns: ['date']);
    return [
      for (final r in rows)
        if (r['date'] case final String d) d,
    ];
  }

  Future<void> insert(MealPlanEntry e) async {
    await _db.insert('meal_plan_entries', e.toRow());
  }

  Future<void> updateServings(String id, int servings) async {
    await _db.update(
      'meal_plan_entries',
      {'servings': servings},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> delete(String id) async {
    await _db.delete('meal_plan_entries', where: 'id = ?', whereArgs: [id]);
  }

  /// Áp dụng bản xem trước AI trong một transaction (PLAN_PHASE2 §4.1).
  /// [overwrite] false: chỉ thêm vào ô (ngày + bữa) đang trống; true: xoá các ô
  /// thuộc [from]..[to] và [meals] rồi thêm. Trả số món đã thêm.
  Future<int> applyPicks({
    required List<AiPlanPick> picks,
    required String from,
    required String to,
    required Set<MealType> meals,
    required bool overwrite,
    required int servings,
    required int nowMs,
  }) async {
    return _db.transaction((txn) async {
      if (overwrite) {
        final codes = [for (final m in meals) m.code];
        final marks = List.filled(codes.length, '?').join(',');
        await txn.delete(
          'meal_plan_entries',
          where: 'date >= ? AND date <= ? AND meal IN ($marks)',
          whereArgs: [from, to, ...codes],
        );
      }
      final taken = <String>{};
      if (!overwrite) {
        final rows = await txn.query(
          'meal_plan_entries',
          columns: ['date', 'meal'],
          where: 'date >= ? AND date <= ?',
          whereArgs: [from, to],
        );
        for (final r in rows) {
          taken.add('${r['date']}|${r['meal']}');
        }
      }
      var added = 0;
      for (final p in picks) {
        if (taken.contains('${p.date}|${p.meal.code}')) continue;
        await txn.insert(
          'meal_plan_entries',
          MealPlanEntry(
            id: const Uuid().v4(),
            date: p.date,
            meal: p.meal,
            recipeId: p.recipe.id,
            servings: servings,
            createdAtMs: nowMs,
          ).toRow(),
        );
        added++;
      }
      return added;
    });
  }
}
