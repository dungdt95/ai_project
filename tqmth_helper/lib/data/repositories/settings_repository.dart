import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';

/// Lưu cài đặt ứng dụng (không bao giờ lưu API key — bí mật chỉ lưu trong flutter_secure_storage).
class SettingsRepository {
  final AppDatabase _appDb;

  SettingsRepository({AppDatabase? appDb}) : _appDb = appDb ?? AppDatabase();

  Future<String?> get(String key) async {
    final db = await _appDb.database;
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final v = rows.first['value'];
    return v is String ? v : v?.toString();
  }

  Future<void> set(String key, String value) async {
    final db = await _appDb.database;
    await db.insert(
      'settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> remove(String key) async {
    final db = await _appDb.database;
    await db.delete('settings', where: 'key = ?', whereArgs: [key]);
  }
}
