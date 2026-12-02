import '../database/app_database.dart';
import '../models/category.dart';

class CategoryRepository {
  final _db = AppDatabase();

  /// Chỉ trả danh mục `income`/`expense`; danh mục hệ thống `transfer` không bao giờ hiện
  /// trong picker, màn danh mục hay bộ lọc.
  Future<List<Category>> getAll({String? type}) async {
    final db = await _db.database;
    final maps = type != null
        ? await db.query('categories',
            where: "type = ? AND type IN ('income', 'expense')", whereArgs: [type])
        : await db.query('categories', where: "type IN ('income', 'expense')");
    return maps.map(Category.fromMap).toList();
  }

  /// Danh mục hệ thống "Chuyển tiền" dùng cho giao dịch chuyển tiền.
  Future<Category?> getTransfer() async {
    final db = await _db.database;
    final maps = await db.query('categories', where: "type = 'transfer'", limit: 1);
    return maps.isEmpty ? null : Category.fromMap(maps.first);
  }

  Future<Category?> getById(int id) async {
    final db = await _db.database;
    final maps = await db.query('categories', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return Category.fromMap(maps.first);
  }

  Future<int> insert(Category c) async {
    if (c.type == 'transfer') {
      throw ArgumentError('Không thể tạo danh mục chuyển tiền');
    }
    final db = await _db.database;
    return db.insert('categories', c.toMap());
  }

  /// Danh mục hệ thống `transfer` không sửa được.
  Future<void> update(Category c) async {
    final db = await _db.database;
    await db.update('categories', c.toMap(),
        where: "id = ? AND type != 'transfer'", whereArgs: [c.id]);
  }

  /// Trả số giao dịch đang dùng danh mục; > 0 thì không xóa (tránh vi phạm khóa ngoại).
  /// Trả 0 khi đã xóa (hoặc danh mục mặc định/hệ thống, không bao giờ bị xóa).
  Future<int> deleteIfUnused(int id) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      final used = await txn.rawQuery(
        'SELECT COUNT(*) AS n FROM transactions WHERE category_id = ?',
        [id],
      );
      // Mẫu định kỳ cũng giữ khóa ngoại tới danh mục.
      final templates = await txn.rawQuery(
        'SELECT COUNT(*) AS n FROM recurring_transactions WHERE category_id = ?',
        [id],
      );
      final count = ((used.first['n'] as int?) ?? 0) + ((templates.first['n'] as int?) ?? 0);
      if (count > 0) return count;
      await txn.delete('categories',
          where: "id = ? AND is_default = 0 AND type != 'transfer'", whereArgs: [id]);
      return 0;
    });
  }
}
