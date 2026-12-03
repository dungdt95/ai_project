import 'package:sqflite/sqflite.dart';

import '../core/database/app_database.dart';
import '../models/cooking_stats.dart';
import '../models/journal_entry.dart';

/// Đọc/ghi nhật ký bếp trên bảng `cooking_logs` (bản ghi do `logCooked` tạo).
class JournalRepository {
  JournalRepository(this._appDb);

  final AppDatabase _appDb;

  Database get _db => _appDb.db;

  List<JournalEntry> _entries(List<Map<String, Object?>> rows) => [
    for (final r in rows) ?JournalEntry.fromRow(r),
  ];

  Future<JournalEntry?> getById(int id) async {
    final rows = await _db.query(
      'cooking_logs',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : JournalEntry.fromRow(rows.first);
  }

  /// Mới nhất trước.
  Future<List<JournalEntry>> list({String? recipeId}) async => _entries(
    await _db.query(
      'cooking_logs',
      where: recipeId == null ? null : 'recipe_id = ?',
      whereArgs: recipeId == null ? null : [recipeId],
      orderBy: 'cooked_at_ms DESC, id DESC',
    ),
  );

  Future<JournalEntry?> latestFor(String recipeId) async {
    final rows = await _db.query(
      'cooking_logs',
      where: 'recipe_id = ?',
      whereArgs: [recipeId],
      orderBy: 'cooked_at_ms DESC, id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : JournalEntry.fromRow(rows.first);
  }

  /// Số lần nấu từ [sinceMs] đến nay (Home: 7 ngày gần nhất).
  Future<int> countSince(int sinceMs) async =>
      Sqflite.firstIntValue(
        await _db.rawQuery(
          'SELECT COUNT(*) FROM cooking_logs WHERE cooked_at_ms >= ?',
          [sinceMs],
        ),
      ) ??
      0;

  /// Mọi lần nấu cho thống kê (không kèm ảnh/ghi chú). Dòng sai kiểu bị bỏ qua.
  Future<List<CookLog>> cookLogs() async {
    final rows = await _db.query(
      'cooking_logs',
      columns: ['recipe_id', 'cooked_at_ms', 'servings'],
    );
    return [
      for (final r in rows)
        if (r['recipe_id'] case final String id when id.isNotEmpty)
          if (r['cooked_at_ms'] case final int ms)
            CookLog(
              recipeId: id,
              cookedAtMs: ms,
              servings: r['servings'] is int ? r['servings']! as int : 0,
            ),
    ];
  }

  /// Số nhật ký có ảnh hoặc ghi chú (huy hiệu "Người ghi chép").
  Future<int> countWithPhotoOrNote() async =>
      Sqflite.firstIntValue(
        await _db.rawQuery(
          'SELECT COUNT(*) FROM cooking_logs WHERE '
          "(photo_path IS NOT NULL AND photo_path != '') OR "
          "(note IS NOT NULL AND TRIM(note) != '')",
        ),
      ) ??
      0;

  /// Ghi đủ 4 trường nhật ký. Trả false nếu bản ghi không còn.
  Future<bool> saveDetails(
    int id, {
    required String? photoPath,
    required int? rating,
    required String note,
    required String? aiFeedback,
  }) async =>
      await _db.update(
        'cooking_logs',
        {
          'photo_path': photoPath,
          'rating': rating,
          'note': note,
          'ai_feedback': aiFeedback,
        },
        where: 'id = ?',
        whereArgs: [id],
      ) >
      0;

  Future<void> delete(int id) =>
      _db.delete('cooking_logs', where: 'id = ?', whereArgs: [id]);
}
