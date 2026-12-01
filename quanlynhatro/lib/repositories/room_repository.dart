import '../database/database_helper.dart';
import '../models/room.dart';
import '../services/media_store.dart';
import 'tenant_repository.dart';

class RoomRepository {
  Future<List<Room>> getAll({int? locationId}) async {
    final db = await DatabaseHelper.instance.db;
    final rows = locationId != null
        ? await db.query('rooms',
            where: 'location_id = ?',
            whereArgs: [locationId],
            orderBy: 'room_number ASC')
        : await db.query('rooms', orderBy: 'room_number ASC');
    return rows.map(Room.fromMap).toList();
  }

  Future<List<int>> getIdsByLocation(int locationId) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('rooms',
        columns: ['id'],
        where: 'location_id = ?',
        whereArgs: [locationId]);
    return rows.map((r) => r['id'] as int).toList();
  }

  Future<Room?> getById(int id) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('rooms', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return Room.fromMap(rows.first);
  }

  Future<int> insert(Room room) async {
    final db = await DatabaseHelper.instance.db;
    final map = room.toMap()..remove('id');
    return db.insert('rooms', map);
  }

  Future<int> update(Room room) async {
    final db = await DatabaseHelper.instance.db;
    return db.update('rooms', room.toMap(),
        where: 'id = ?', whereArgs: [room.id]);
  }

  Future<int> delete(int id) async {
    final db = await DatabaseHelper.instance.db;
    final tenantRows = await db
        .query('tenants', columns: ['id'], where: 'room_id = ?', whereArgs: [id]);
    final files = await TenantRepository.docPathsOf(
        db, tenantRows.map((r) => r['id'] as int).toList());
    final n = await db.transaction((txn) async {
      // Bảng con: payments (qua invoice), room_members (qua tenant).
      await txn.delete('payments',
          where: 'invoice_id IN (SELECT id FROM invoices WHERE room_id = ?)',
          whereArgs: [id]);
      await txn.delete('room_members',
          where: 'tenant_id IN (SELECT id FROM tenants WHERE room_id = ?)',
          whereArgs: [id]);
      // Tài sản + bảo trì theo phòng (khoản chi đã tạo từ bảo trì được giữ lại
      // vì thuộc sổ chi của địa điểm).
      await txn.delete('room_assets', where: 'room_id = ?', whereArgs: [id]);
      await txn
          .delete('maintenance_logs', where: 'room_id = ?', whereArgs: [id]);
      await txn.delete('tenants', where: 'room_id = ?', whereArgs: [id]);
      await txn.delete('invoices', where: 'room_id = ?', whereArgs: [id]);
      return txn.delete('rooms', where: 'id = ?', whereArgs: [id]);
    });
    // Xóa file ảnh giấy tờ của khách/người ở cùng (best-effort).
    for (final f in files) {
      await MediaStore.instance.delete(f);
    }
    return n;
  }
}
