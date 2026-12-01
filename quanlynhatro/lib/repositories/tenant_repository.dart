import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/tenant.dart';
import '../services/media_store.dart';

/// Ảnh giấy tờ của khách (cột tương ứng trong bảng `tenants`).
enum TenantDoc {
  idFront('id_front_path'),
  idBack('id_back_path'),
  contract('contract_image_path');

  final String column;
  const TenantDoc(this.column);
}

class TenantRepository {
  Future<List<Tenant>> getAll({bool currentOnly = false}) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query(
      'tenants',
      where: currentOnly ? 'is_current = 1' : null,
      orderBy: 'is_current DESC, contract_start DESC',
    );
    return rows.map(Tenant.fromMap).toList();
  }

  Future<Tenant?> getById(int id) async {
    final db = await DatabaseHelper.instance.db;
    final rows =
        await db.query('tenants', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return Tenant.fromMap(rows.first);
  }

  Future<Tenant?> getCurrentByRoom(int roomId) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query(
      'tenants',
      where: 'room_id = ? AND is_current = 1',
      whereArgs: [roomId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Tenant.fromMap(rows.first);
  }

  Future<List<Tenant>> getByRoom(int roomId) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query(
      'tenants',
      where: 'room_id = ?',
      whereArgs: [roomId],
      orderBy: 'is_current DESC, contract_start DESC',
    );
    return rows.map(Tenant.fromMap).toList();
  }

  Future<int> insert(Tenant tenant) async {
    final db = await DatabaseHelper.instance.db;
    final map = tenant.toMap()..remove('id');
    return db.insert('tenants', map);
  }

  Future<int> update(Tenant tenant) async {
    final db = await DatabaseHelper.instance.db;
    return db.update('tenants', tenant.toMap(),
        where: 'id = ?', whereArgs: [tenant.id]);
  }

  /// Chỉ cập nhật đường dẫn ảnh giấy tờ (null = xóa liên kết ảnh).
  Future<void> setDocPath(int id, TenantDoc doc, String? relPath) async {
    final db = await DatabaseHelper.instance.db;
    await db.update('tenants', {doc.column: relPath},
        where: 'id = ?', whereArgs: [id]);
  }

  /// Đường dẫn ảnh giấy tờ của các khách [tenantIds] và người ở cùng của họ.
  static Future<List<String>> docPathsOf(
      DatabaseExecutor db, List<int> tenantIds) async {
    if (tenantIds.isEmpty) return [];
    final ph = tenantIds.map((_) => '?').join(',');
    final out = <String>[];
    final t = await db.rawQuery(
        'SELECT id_front_path, id_back_path, contract_image_path '
        'FROM tenants WHERE id IN ($ph)',
        tenantIds);
    for (final r in t) {
      for (final v in r.values) {
        if (v is String && v.isNotEmpty) out.add(v);
      }
    }
    final m = await db.rawQuery(
        'SELECT id_front_path, id_back_path FROM room_members '
        'WHERE tenant_id IN ($ph)',
        tenantIds);
    for (final r in m) {
      for (final v in r.values) {
        if (v is String && v.isNotEmpty) out.add(v);
      }
    }
    return out;
  }

  /// Xóa khách + người ở cùng; xóa file ảnh giấy tờ liên quan (best-effort).
  Future<int> delete(int id) async {
    final db = await DatabaseHelper.instance.db;
    final files = await docPathsOf(db, [id]);
    final n = await db.transaction((txn) async {
      await txn.delete('room_members', where: 'tenant_id = ?', whereArgs: [id]);
      return txn.delete('tenants', where: 'id = ?', whereArgs: [id]);
    });
    for (final f in files) {
      await MediaStore.instance.delete(f);
    }
    return n;
  }

  Future<void> markPreviousAsLeft(int roomId) async {
    final db = await DatabaseHelper.instance.db;
    await db.update('tenants', {'is_current': 0},
        where: 'room_id = ? AND is_current = 1', whereArgs: [roomId]);
  }
}
