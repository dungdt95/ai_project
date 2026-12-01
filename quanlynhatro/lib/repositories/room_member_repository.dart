import '../database/database_helper.dart';
import '../models/room_member.dart';
import '../services/media_store.dart';

/// Người ở cùng của một khách thuê.
class RoomMemberRepository {
  Future<List<RoomMember>> listByTenant(int tenantId) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('room_members',
        where: 'tenant_id = ?', whereArgs: [tenantId], orderBy: 'id ASC');
    return rows.map(RoomMember.fromMap).toList();
  }

  Future<RoomMember?> getById(int id) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db
        .query('room_members', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : RoomMember.fromMap(rows.first);
  }

  Future<int> insert(RoomMember m) async {
    final db = await DatabaseHelper.instance.db;
    final map = m.toMap()..remove('id');
    return db.insert('room_members', map);
  }

  Future<int> update(RoomMember m) async {
    final db = await DatabaseHelper.instance.db;
    return db.update('room_members', m.toMap(),
        where: 'id = ?', whereArgs: [m.id]);
  }

  /// Xóa người ở cùng và (best-effort) file ảnh CCCD.
  Future<void> delete(int id) async {
    final m = await getById(id);
    final db = await DatabaseHelper.instance.db;
    await db.delete('room_members', where: 'id = ?', whereArgs: [id]);
    if (m != null) {
      for (final p in [m.idFrontPath, m.idBackPath]) {
        if (p != null) await MediaStore.instance.delete(p);
      }
    }
  }
}
