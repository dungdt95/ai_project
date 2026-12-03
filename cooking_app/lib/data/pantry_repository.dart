import 'package:sqflite/sqflite.dart';

import '../core/database/app_database.dart';
import '../models/pantry_item.dart';

/// Truy cập bảng `pantry_items`.
class PantryRepository {
  PantryRepository(this._appDb);

  final AppDatabase _appDb;
  Database get _db => _appDb.db;

  /// Sắp theo hạn gần nhất trước, món không rõ hạn cuối, rồi theo tên.
  Future<List<PantryItem>> list() async {
    final rows = await _db.query(
      'pantry_items',
      orderBy: 'expires_at_ms IS NULL, expires_at_ms, name_key',
    );
    return [for (final r in rows) ?PantryItem.fromRow(r)];
  }

  Future<PantryItem?> getById(String id) async {
    final rows = await _db.query(
      'pantry_items',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : PantryItem.fromRow(rows.first);
  }

  Future<void> insert(PantryItem item) async {
    await _db.insert('pantry_items', item.toRow());
  }

  Future<void> update(PantryItem item) async {
    await _db.update(
      'pantry_items',
      item.toRow(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> delete(String id) async {
    await _db.delete('pantry_items', where: 'id = ?', whereArgs: [id]);
  }

  Future<Set<int>> usedNotificationIds() async {
    final rows = await _db.query(
      'pantry_items',
      columns: ['notification_id'],
      where: 'notification_id IS NOT NULL',
    );
    return {
      for (final r in rows)
        if (r['notification_id'] case final int id) id,
    };
  }
}
