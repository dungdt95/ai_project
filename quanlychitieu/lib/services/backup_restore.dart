import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../data/database/schema.dart';

class RestoreResult {
  final bool success;
  final bool cancelled;
  final String message;
  const RestoreResult.ok(this.message)
      : success = true,
        cancelled = false;
  const RestoreResult.fail(this.message)
      : success = false,
        cancelled = false;
  const RestoreResult.cancelled()
      : success = false,
        cancelled = true,
        message = 'Không có file được chọn';
}

/// Dựng và khôi phục nội dung backup. Tách khỏi file picker/share để test được bằng DB in-memory.
class BackupRestore {
  /// Thứ tự chèn (bảng cha trước). Xóa theo thứ tự ngược lại.
  static const tables = [
    'categories', 'banks', 'borrowers', 'wallets', 'transactions', 'bank_deposits',
    'loans', 'loan_payments', 'settings', 'calendar_notes', 'budgets',
    'recurring_transactions', 'pending_bank_transactions',
  ];

  /// File backup cũ không có `schema_version` được tạo khi DB ở v2.
  static const _legacySchemaVersion = 2;

  static Future<Map<String, dynamic>> buildBackup(Database db) async {
    final backup = <String, dynamic>{
      'schema_version': kDatabaseVersion,
      'exported_at': DateTime.now().toIso8601String(),
    };
    for (final table in tables) {
      backup[table] = await db.query(table);
    }
    return backup;
  }

  /// Kiểm tra toàn bộ file **trước** khi xóa; xóa + chèn nằm trong một transaction nên
  /// lỗi giữa chừng sẽ rollback, dữ liệu cũ còn nguyên.
  static Future<RestoreResult> restoreFromJson(Database db, String content) async {
    const invalid = 'File không phải bản sao lưu hợp lệ. Dữ liệu hiện tại không bị thay đổi.';

    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } on FormatException {
      return const RestoreResult.fail(invalid);
    }
    if (decoded is! Map<String, dynamic>) return const RestoreResult.fail(invalid);
    final backup = decoded;

    if (backup['categories'] is! List || backup['transactions'] is! List) {
      return const RestoreResult.fail(invalid);
    }

    final rawVersion = backup['schema_version'];
    if (rawVersion != null && rawVersion is! int) return const RestoreResult.fail(invalid);
    final fromVersion = (rawVersion as int?) ?? _legacySchemaVersion;
    if (fromVersion > kDatabaseVersion) {
      return const RestoreResult.fail(
          'Bản sao lưu được tạo bởi phiên bản ứng dụng mới hơn. Hãy cập nhật ứng dụng rồi thử lại.');
    }

    for (final table in tables) {
      final rows = backup[table];
      if (rows == null) continue;
      if (rows is! List || rows.any((r) => r is! Map)) return const RestoreResult.fail(invalid);
    }

    try {
      await db.transaction((txn) async {
        for (final table in tables.reversed) {
          await txn.delete(table);
        }
        for (final table in tables) {
          final rows = backup[table] as List?;
          if (rows == null || rows.isEmpty) continue;
          // Bỏ cột không có trong bảng hiện tại (file từ bản khác).
          final info = await txn.rawQuery('PRAGMA table_info($table)');
          final columns = info.map((c) => c['name'] as String).toSet();
          for (final row in rows) {
            final values = <String, Object?>{
              for (final e in (row as Map).entries)
                if (columns.contains(e.key)) e.key as String: e.value as Object?,
            };
            await txn.insert(table, values, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
        await SchemaFixups.afterRestore(txn, fromVersion);
      });
    } catch (e) {
      debugPrint('restore thất bại: ${e.runtimeType}');
      return const RestoreResult.fail(
          'Khôi phục thất bại do dữ liệu trong file không hợp lệ. Dữ liệu hiện tại không bị thay đổi.');
    }
    return const RestoreResult.ok('Khôi phục thành công!');
  }
}
