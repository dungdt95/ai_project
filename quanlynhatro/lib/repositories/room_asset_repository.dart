import '../database/database_helper.dart';
import '../models/room_asset.dart';

/// Tài sản bàn giao của phòng.
class RoomAssetRepository {
  Future<List<RoomAsset>> listByRoom(int roomId) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('room_assets',
        where: 'room_id = ?', whereArgs: [roomId], orderBy: 'id ASC');
    return rows.map(RoomAsset.fromMap).toList();
  }

  Future<int> insert(RoomAsset a) async {
    final db = await DatabaseHelper.instance.db;
    final map = a.toMap()..remove('id');
    return db.insert('room_assets', map);
  }

  Future<int> update(RoomAsset a) async {
    final db = await DatabaseHelper.instance.db;
    return db
        .update('room_assets', a.toMap(), where: 'id = ?', whereArgs: [a.id]);
  }

  Future<void> delete(int id) async {
    final db = await DatabaseHelper.instance.db;
    await db.delete('room_assets', where: 'id = ?', whereArgs: [id]);
  }
}
