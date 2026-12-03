import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/app_settings.dart';
import '../database/meeting_repository.dart';
import '../utils/json_utils.dart';
import 'settings_service.dart';

/// Thống kê kết quả sau khi khôi phục từ file sao lưu.
class BackupRestoreResult {
  const BackupRestoreResult({
    required this.meetingsCount,
    required this.segmentsCount,
    required this.actionItemsCount,
    required this.bookmarksCount,
    required this.chatsCount,
  });

  final int meetingsCount;
  final int segmentsCount;
  final int actionItemsCount;
  final int bookmarksCount;
  final int chatsCount;
}

/// Sao lưu & khôi phục toàn bộ dữ liệu cuộc họp + cài đặt (KHÔNG bao gồm API Key).
class BackupService {
  BackupService({
    required this.repository,
    required this.settingsService,
  });

  final MeetingRepository repository;
  final SettingsService settingsService;

  static const int currentSchemaVersion = 1;

  /// Xuất toàn bộ bảng SQLite + cài đặt (đã loại bỏ hoàn toàn `geminiApiKey`) ra chuỗi JSON.
  Future<String> exportBackupJson({bool pretty = true}) async {
    final tables = await repository.exportRawDatabaseTables();
    final settings = await settingsService.load();

    // Tuyệt đối không xuất API Key vào file sao lưu.
    final safeSettings = Map<String, dynamic>.from(settings.toJson())
      ..remove('geminiApiKey');

    final payload = {
      'schemaVersion': currentSchemaVersion,
      'appName': 'voice_minutes_app',
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': safeSettings,
      'meetings': tables['meetings'] ?? const [],
      'transcriptSegments': tables['transcript_segments'] ?? const [],
      'actionItems': tables['action_items'] ?? const [],
      'bookmarks': tables['meeting_bookmarks'] ?? const [],
      'chats': tables['meeting_chats'] ?? const [],
    };

    if (pretty) {
      return const JsonEncoder.withIndent('  ').convert(payload);
    }
    return jsonEncode(payload);
  }

  /// Tạo file `.json` tạm và mở Share Sheet để lưu lên Google Drive / iCloud / Files.
  Future<ShareResult> shareBackupFile({Rect? sharePositionOrigin}) async {
    final jsonContent = await exportBackupJson();
    final tempDir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File(p.join(tempDir.path, 'voice_minutes_backup_$stamp.json'));
    await file.writeAsString(jsonContent, flush: true);

    return SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'Sao lưu dữ liệu AI Voice Minutes ($stamp)',
        text: 'File sao lưu biên bản cuộc họp & cài đặt (không chứa API Key).',
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }

  /// Đọc file JSON sao lưu, hợp nhất an toàn theo `id` và giữ nguyên `geminiApiKey` hiện tại.
  Future<BackupRestoreResult> importBackupJson(String rawJson) async {
    final Map<String, dynamic> data;
    try {
      data = JsonUtils.decodeJsonObject(rawJson);
    } catch (_) {
      throw const FormatException(
        'File sao lưu không phải JSON hợp lệ.',
      );
    }

    final schemaVersion = JsonUtils.parseInt(data['schemaVersion']);
    if (schemaVersion <= 0 || schemaVersion > currentSchemaVersion) {
      throw const FormatException(
        'Phiên bản file sao lưu không được hỗ trợ.',
      );
    }

    final rawMeetings = data['meetings'];
    if (rawMeetings is! List) {
      throw const FormatException(
        'File sao lưu thiếu danh sách cuộc họp (`meetings`).',
      );
    }

    List<Map<String, dynamic>> asMapList(dynamic value) {
      if (value is! List) return const [];
      return value
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    }

    final meetings = asMapList(rawMeetings);
    final segments = asMapList(data['transcriptSegments']);
    final actionItems = asMapList(data['actionItems']);
    final bookmarks = asMapList(data['bookmarks']);
    final chats = asMapList(data['chats']);

    await repository.mergeBackupTables(
      meetings: meetings,
      segments: segments,
      actionItems: actionItems,
      bookmarks: bookmarks,
      chats: chats,
    );

    if (data['settings'] is Map) {
      final current = await settingsService.load();
      final incomingMap = Map<String, dynamic>.from(data['settings'] as Map)
        ..remove('geminiApiKey');
      final imported = AppSettings.fromJson(incomingMap);
      // Luôn giữ nguyên API Key cục bộ đang cấu hình trên thiết bị.
      await settingsService.save(
        imported.copyWith(geminiApiKey: current.geminiApiKey),
      );
    }

    return BackupRestoreResult(
      meetingsCount: meetings.length,
      segmentsCount: segments.length,
      actionItemsCount: actionItems.length,
      bookmarksCount: bookmarks.length,
      chatsCount: chats.length,
    );
  }
}
