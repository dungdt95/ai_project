import 'package:sqflite/sqflite.dart';

import '../core/database/app_database.dart';
import '../models/shopping_item.dart';

/// Truy cập bảng `shopping_items`.
class ShoppingRepository {
  ShoppingRepository(this._appDb);

  final AppDatabase _appDb;
  Database get _db => _appDb.db;

  Future<List<ShoppingItem>> list() async {
    final rows = await _db.query(
      'shopping_items',
      orderBy: 'created_at_ms, name_key',
    );
    return [for (final r in rows) ?ShoppingItem.fromRow(r)];
  }

  Future<void> insert(ShoppingItem item) async {
    await _db.insert('shopping_items', item.toRow());
  }

  Future<void> setChecked(String id, bool checked) async {
    await _db.update(
      'shopping_items',
      {'checked': checked ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> delete(String id) async {
    await _db.delete('shopping_items', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteChecked() async {
    await _db.delete('shopping_items', where: 'checked = 1');
  }

  Future<void> deleteAll() async {
    await _db.delete('shopping_items');
  }

  /// Tạo lại danh sách: xoá các dòng `plan` CHƯA tick rồi thêm [fresh]; dòng
  /// `manual` và dòng đã tick giữ nguyên. Trong một transaction.
  Future<void> replacePlanItems(List<ShoppingItem> fresh) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'shopping_items',
        where: 'source = ? AND checked = 0',
        whereArgs: [ShoppingSource.plan.code],
      );
      for (final i in fresh) {
        await txn.insert('shopping_items', i.toRow());
      }
    });
  }
}
