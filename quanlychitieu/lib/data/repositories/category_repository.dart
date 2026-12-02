import '../database/app_database.dart';
import '../models/category.dart';

class CategoryRepository {
  final _db = AppDatabase();

  Future<List<Category>> getAll({String? type}) async {
    final db = await _db.database;
    final maps = type != null
        ? await db.query('categories', where: 'type = ?', whereArgs: [type])
        : await db.query('categories');
    return maps.map(Category.fromMap).toList();
  }

  Future<Category?> getById(int id) async {
    final db = await _db.database;
    final maps = await db.query('categories', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return Category.fromMap(maps.first);
  }

  Future<int> insert(Category c) async {
    final db = await _db.database;
    return db.insert('categories', c.toMap());
  }

  Future<void> update(Category c) async {
    final db = await _db.database;
    await db.update('categories', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
  }

  /// Trả số giao dịch đang dùng danh mục; > 0 thì không xóa (tránh vi phạm khóa ngoại).
  /// Trả 0 khi đã xóa (hoặc danh mục mặc định, không bao giờ bị xóa).
  Future<int> deleteIfUnused(int id) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      final used = await txn.rawQuery(
        'SELECT COUNT(*) AS n FROM transactions WHERE category_id = ?',
        [id],
      );
      final count = (used.first['n'] as int?) ?? 0;
      if (count > 0) return count;
      await txn.delete('categories', where: 'id = ? AND is_default = 0', whereArgs: [id]);
      return 0;
    });
  }
}
