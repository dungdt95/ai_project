import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';
import '../../services/bank_capture/bank_registry.dart';

class SettingsRepository {
  static const _kBankCaptureEnabled = 'bank_capture_enabled';
  static const _kBankCapturePackages = 'bank_capture_packages';
  static const _kBankCaptureWalletMap = 'bank_capture_wallet_map';

  final _db = AppDatabase();

  Future<String?> get(String key) async {
    final db = await _db.database;
    final maps = await db.query('settings', where: 'key = ?', whereArgs: [key]);
    if (maps.isEmpty) return null;
    return maps.first['value'] as String?;
  }

  Future<void> set(String key, String value) async {
    final db = await _db.database;
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> getReminderDays() async {
    final v = await get('due_reminder_days');
    return int.tryParse(v ?? '3') ?? 3;
  }

  Future<String> getTheme() async => (await get('theme')) ?? 'light';

  // Key `pin_enabled` giữ nguyên để tương thích backup cũ; thực chất là khóa bằng khóa máy.
  Future<bool> isPinEnabled() async => (await get('pin_enabled')) == 'true';

  Future<void> setPinEnabled(bool enabled) => set('pin_enabled', enabled.toString());

  Future<bool> isBankCaptureEnabled() async => (await get(_kBankCaptureEnabled)) == 'true';

  Future<void> setBankCaptureEnabled(bool enabled) =>
      set(_kBankCaptureEnabled, enabled.toString());

  Future<List<String>> getBankCapturePackages() async {
    final raw = await get(_kBankCapturePackages);
    if (raw == null) return BankRegistry.defaultEnabledPackages;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<String>().toList();
      }
    } on FormatException {
      // Dữ liệu cấu hình hỏng -> quay về danh sách mặc định an toàn.
    }
    return BankRegistry.defaultEnabledPackages;
  }

  Future<void> setBankCapturePackages(List<String> packages) =>
      set(_kBankCapturePackages, jsonEncode(packages));

  Future<Map<String, int>> getBankWalletMap() async {
    final raw = await get(_kBankCaptureWalletMap);
    return _parseWalletMap(raw);
  }

  Future<void> setBankWalletMap(Map<String, int> map) =>
      set(_kBankCaptureWalletMap, jsonEncode(map));

  Future<void> setBankWallet(String packageName, int? walletId) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'settings',
        where: 'key = ?',
        whereArgs: [_kBankCaptureWalletMap],
      );
      final raw = rows.isEmpty ? null : rows.first['value'] as String?;
      final map = _parseWalletMap(raw);
      if (walletId == null) {
        map.remove(packageName);
      } else {
        map[packageName] = walletId;
      }
      await txn.insert(
        'settings',
        {'key': _kBankCaptureWalletMap, 'value': jsonEncode(map)},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  static Map<String, int> _parseWalletMap(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final result = <String, int>{};
      for (final entry in decoded.entries) {
        final key = entry.key;
        final val = entry.value;
        if (key is String && val is int) {
          result[key] = val;
        } else if (key is String && val is num) {
          result[key] = val.toInt();
        }
      }
      return result;
    } on FormatException {
      return {};
    }
  }
}
