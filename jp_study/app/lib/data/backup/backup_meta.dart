import 'dart:convert';

/// Lỗi sao lưu/khôi phục; [message] là tiếng Việt, hiển thị thẳng cho người dùng.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Phiên bản định dạng file `.jpbackup` (khung zip + `meta.json`).
const backupFormatVersion = 1;

/// `meta.json` trong file `.jpbackup`.
class BackupMeta {
  const BackupMeta({
    required this.backupVersion,
    required this.progressSchemaVersion,
    required this.createdAt,
    required this.appVersion,
    required this.cardCount,
    required this.attemptCount,
    required this.noteCount,
  });

  final int backupVersion;
  final int progressSchemaVersion;

  /// UTC.
  final DateTime createdAt;
  final String appVersion;
  final int cardCount, attemptCount, noteCount;

  Map<String, Object?> toJson() => {
    'backup_version': backupVersion,
    'progress_schema_version': progressSchemaVersion,
    'created_at': createdAt.toUtc().toIso8601String(),
    'app_version': appVersion,
    'card_count': cardCount,
    'attempt_count': attemptCount,
    'note_count': noteCount,
  };

  String toJsonString() => jsonEncode(toJson());

  /// Đọc `meta.json`; sai kiểu/thiếu trường → [BackupException] (không ném TypeError thô).
  factory BackupMeta.parse(String source) {
    final Object? j;
    try {
      j = jsonDecode(source);
    } on FormatException {
      throw const BackupException('meta.json của bản sao lưu không phải JSON hợp lệ.');
    }
    if (j is! Map<String, Object?>) throw const BackupException('meta.json của bản sao lưu không đúng định dạng.');
    final map = j;
    int intOf(String key) {
      final v = map[key];
      if (v is int) return v;
      throw BackupException('meta.json thiếu hoặc sai kiểu trường "$key".');
    }

    final created = DateTime.tryParse('${map['created_at']}');
    if (created == null) throw const BackupException('meta.json có "created_at" không hợp lệ.');
    final app = map['app_version'];
    return BackupMeta(
      backupVersion: intOf('backup_version'),
      progressSchemaVersion: intOf('progress_schema_version'),
      createdAt: created.toUtc(),
      appVersion: app is String ? app : '?',
      cardCount: intOf('card_count'),
      attemptCount: intOf('attempt_count'),
      noteCount: intOf('note_count'),
    );
  }
}

/// Tên file: `jpstudy_backup_YYYY-MM-DD_HHmm.jpbackup` theo giờ địa phương của [at].
String backupFileName(DateTime at) {
  final l = at.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return 'jpstudy_backup_${l.year}-${two(l.month)}-${two(l.day)}_${two(l.hour)}${two(l.minute)}.jpbackup';
}
