import '../database/database_helper.dart';
import '../models/location.dart';
import '../services/media_store.dart';

class LocationRepository {
  Future<List<Location>> getAll() async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('locations', orderBy: 'sort_order ASC, name ASC');
    return rows.map(Location.fromMap).toList();
  }

  Future<Location?> getById(int id) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('locations', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return Location.fromMap(rows.first);
  }

  Future<int> insert(Location location) async {
    final db = await DatabaseHelper.instance.db;
    final map = location.toMap()..remove('id');
    map['created_at'] = DateTime.now().toIso8601String();
    return db.insert('locations', map);
  }

  Future<int> update(Location location) async {
    final db = await DatabaseHelper.instance.db;
    return db.update('locations', location.toMap(),
        where: 'id = ?', whereArgs: [location.id]);
  }

  Future<bool> hasRooms(int locationId) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM rooms WHERE location_id = ?',
      [locationId],
    );
    return ((rows.first['c'] as int?) ?? 0) > 0;
  }

  Future<int> delete(int id) async {
    final db = await DatabaseHelper.instance.db;
    final receipts = await db.query('expenses',
        columns: ['receipt_image_path'],
        where: 'location_id = ? AND receipt_image_path IS NOT NULL',
        whereArgs: [id]);
    final n = await db.transaction((txn) async {
      await txn.delete('expenses', where: 'location_id = ?', whereArgs: [id]);
      return txn.delete('locations', where: 'id = ?', whereArgs: [id]);
    });
    for (final r in receipts) {
      await MediaStore.instance.delete(r['receipt_image_path'] as String);
    }
    return n;
  }
}
