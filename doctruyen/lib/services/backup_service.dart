import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../core/constants/app_constants.dart';
import '../data/database/app_database.dart';

/// Lỗi khi sao lưu hoặc phục hồi (thông điệp tiếng Việt hiển thị cho người dùng).
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Thông tin tóm tắt của một tệp sao lưu trước khi người dùng xác nhận phục hồi.
class BackupInfo {
  const BackupInfo({
    required this.formatVersion,
    required this.schemaVersion,
    required this.exportedAt,
    required this.bookCount,
    required this.chapterCount,
    required this.bookmarkCount,
    required this.statsDayCount,
    required this.hasApiKey,
  });

  final int formatVersion;
  final int schemaVersion;
  final DateTime? exportedAt;
  final int bookCount;
  final int chapterCount;
  final int bookmarkCount;
  final int statsDayCount;
  final bool hasApiKey;
}

/// Sao lưu & phục hồi toàn bộ dữ liệu (SQLite + cài đặt) dưới dạng tệp nén
/// `.dtbackup` (ZIP chứa `backup.json`) để lưu trên Google Drive hoặc bộ nhớ máy.
class BackupService {
  BackupService(
    this._database,
    this._prefs, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _database;
  final SharedPreferences _prefs;
  final DateTime Function() _clock;

  static const int formatVersion = 1;
  static const String fileExtension = '.dtbackup';
  static const String _entryName = 'backup.json';

  /// Thứ tự chèn: bảng cha trước bảng con.
  static const List<String> _insertOrder = [
    Tables.books,
    Tables.arcs,
    Tables.chapters,
    Tables.bookmarks,
    Tables.readingStats,
  ];

  /// Thứ tự xóa: bảng con trước bảng cha.
  static const List<String> _deleteOrder = [
    Tables.readingStats,
    Tables.bookmarks,
    Tables.chapters,
    Tables.arcs,
    Tables.books,
  ];

  /// Các khóa SharedPreferences cần sao lưu (không gồm API key trừ khi bật tùy chọn).
  static const Set<String> _prefKeys = {
    'readingFontSize',
    'readingLineHeight',
    'readingMargin',
    'readingTheme',
    'readingFont',
    'readingPageMode',
    'ttsSpeed',
    'ttsPitch',
    'ttsVoiceName',
    'ttsVoiceLocale',
    'ttsEngine',
    'driveIgnoredFolders',
    'geminiModel',
    'aiTargetWords',
    'aiAutoSummarize',
  };

  static const String _apiKeyPref = 'geminiApiKey';

  /// Tạo tên tệp mặc định dạng `doctruyen_YYYYMMDD_HHmm.dtbackup`.
  String suggestedFileName() {
    final d = _clock();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'doctruyen_${d.year}${two(d.month)}${two(d.day)}_'
        '${two(d.hour)}${two(d.minute)}$fileExtension';
  }

  /// Xuất toàn bộ DB + cài đặt ra tệp `.dtbackup` (ZIP nén JSON).
  Future<Uint8List> exportBytes({bool includeApiKey = false}) async {
    final db = _database.db;
    final tables = <String, List<Map<String, Object?>>>{};
    for (final table in _insertOrder) {
      tables[table] = await db.query(table);
    }

    final prefsMap = <String, Object?>{};
    final keysToExport = {
      ..._prefKeys,
      if (includeApiKey) _apiKeyPref,
    };
    for (final k in keysToExport) {
      if (_prefs.containsKey(k)) {
        prefsMap[k] = _prefs.get(k);
      }
    }

    final payload = jsonEncode({
      'format_version': formatVersion,
      'schema_version': AppConstants.dbVersion,
      'app': 'doctruyen',
      'exported_at': _clock().toIso8601String(),
      'tables': tables,
      'prefs': prefsMap,
    });

    final jsonBytes = utf8.encode(payload);
    final archive = Archive()
      ..addFile(ArchiveFile(_entryName, jsonBytes.length, jsonBytes));
    final zipped = ZipEncoder().encode(archive);
    return Uint8List.fromList(zipped);
  }

  /// Đọc thông tin tóm tắt của tệp sao lưu trước khi ghi đè dữ liệu hiện tại.
  static BackupInfo inspect(Uint8List bytes) {
    final decoded = _decodeBackup(bytes);
    final tables = decoded['tables']! as Map<String, Object?>;
    final prefs = (decoded['prefs'] as Map<String, Object?>?) ?? const {};
    int count(String t) => (tables[t] as List<Object?>?)?.length ?? 0;

    final stats = (tables[Tables.readingStats] as List<Object?>?) ?? const [];
    final days = <String>{
      for (final row in stats)
        if (row is Map<String, Object?> && row['day'] is String)
          row['day']! as String,
    };

    final apiKey = (prefs[_apiKeyPref] as String?)?.trim() ?? '';
    return BackupInfo(
      formatVersion: decoded['format_version']! as int,
      schemaVersion: (decoded['schema_version'] as int?) ?? 1,
      exportedAt: DateTime.tryParse('${decoded['exported_at'] ?? ''}'),
      bookCount: count(Tables.books),
      chapterCount: count(Tables.chapters),
      bookmarkCount: count(Tables.bookmarks),
      statsDayCount: days.length,
      hasApiKey: apiKey.isNotEmpty,
    );
  }

  /// Phục hồi toàn bộ dữ liệu từ tệp sao lưu (ghi đè an toàn trong 1 transaction).
  Future<BackupInfo> restore(Uint8List bytes) async {
    final decoded = _decodeBackup(bytes);
    final info = inspect(bytes);
    final tables = decoded['tables']! as Map<String, Object?>;
    final prefs = (decoded['prefs'] as Map<String, Object?>?) ?? const {};

    final db = _database.db;
    await db.transaction((txn) async {
      // Tắt tạm kiểm tra khóa ngoại để khôi phục nguyên vẹn id gốc (last_chapter_id...).
      await txn.execute('PRAGMA foreign_keys = OFF');
      try {
        for (final table in _deleteOrder) {
          await txn.delete(table);
        }
        for (final table in _insertOrder) {
          final rows = tables[table] as List<Object?>?;
          if (rows == null || rows.isEmpty) continue;
          final validCols = await _tableColumns(txn, table);
          for (final raw in rows) {
            if (raw is! Map<String, Object?>) continue;
            final filtered = <String, Object?>{
              for (final e in raw.entries)
                if (validCols.contains(e.key)) e.key: e.value,
            };
            if (filtered.isEmpty) continue;
            await txn.insert(
              table,
              filtered,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      } finally {
        await txn.execute('PRAGMA foreign_keys = ON');
      }
    });

    // Khôi phục SharedPreferences (giữ lại Gemini API Key hiện tại nếu backup không kèm key).
    for (final k in _prefKeys) {
      if (!prefs.containsKey(k)) continue;
      await _writePref(k, prefs[k]);
    }
    if (prefs.containsKey(_apiKeyPref)) {
      final key = (prefs[_apiKeyPref] as String?)?.trim() ?? '';
      if (key.isNotEmpty) {
        await _prefs.setString(_apiKeyPref, key);
      }
    }

    return info;
  }

  Future<Set<String>> _tableColumns(DatabaseExecutor txn, String table) async {
    final info = await txn.rawQuery('PRAGMA table_info($table)');
    return {
      for (final row in info)
        if (row['name'] is String) row['name']! as String,
    };
  }

  Future<void> _writePref(String key, Object? value) async {
    if (value is bool) {
      await _prefs.setBool(key, value);
    } else if (value is int) {
      await _prefs.setInt(key, value);
    } else if (value is double) {
      await _prefs.setDouble(key, value);
    } else if (value is num) {
      await _prefs.setDouble(key, value.toDouble());
    } else if (value is String) {
      await _prefs.setString(key, value);
    } else if (value is List) {
      await _prefs.setStringList(key, value.map((e) => '$e').toList());
    }
  }

  static Map<String, Object?> _decodeBackup(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const BackupException('Tệp sao lưu rỗng.');
    }
    String jsonText;
    // Hỗ trợ cả tệp nén ZIP (.dtbackup) lẫn JSON thuần.
    if (bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
      try {
        final archive = ZipDecoder().decodeBytes(bytes);
        final entry = archive.files.where(
          (f) => f.isFile && f.name.toLowerCase().endsWith('.json'),
        );
        if (entry.isEmpty) {
          throw const BackupException(
            'Tệp ZIP không chứa dữ liệu sao lưu hợp lệ.',
          );
        }
        final content = entry.first.content as List<int>;
        jsonText = utf8.decode(content);
      } on BackupException {
        rethrow;
      } catch (_) {
        throw const BackupException('Không giải nén được tệp sao lưu — tệp có thể bị hỏng.');
      }
    } else {
      try {
        jsonText = utf8.decode(bytes);
      } catch (_) {
        throw const BackupException('Tệp không đúng định dạng sao lưu của Đọc Truyện.');
      }
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException {
      throw const BackupException('Nội dung tệp sao lưu không hợp lệ hoặc bị hỏng.');
    }
    if (decoded is! Map<String, Object?>) {
      throw const BackupException('Tệp không đúng định dạng sao lưu.');
    }
    if (decoded['app'] != 'doctruyen') {
      throw const BackupException('Tệp này không phải bản sao lưu của app Đọc Truyện.');
    }
    final version = decoded['format_version'];
    if (version is! int) {
      throw const BackupException('Tệp sao lưu thiếu thông tin phiên bản.');
    }
    if (version > formatVersion) {
      throw BackupException(
        'Tệp được tạo bởi phiên bản app mới hơn (v$version). Hãy cập nhật app rồi thử lại.',
      );
    }
    if (decoded['tables'] is! Map<String, Object?>) {
      throw const BackupException('Tệp sao lưu thiếu bảng dữ liệu.');
    }
    return decoded;
  }
}
