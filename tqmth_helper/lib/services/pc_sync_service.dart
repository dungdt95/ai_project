import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants/app_info.dart';
import '../data/repositories/settings_repository.dart';
import 'backup_service.dart';

class PcSyncResult {
  final String updatedAt;
  final String syncNote;
  final int teamsCount;
  final int generalsCount;
  final int tacticsCount;
  final int preservedLocalCount;

  const PcSyncResult({
    required this.updatedAt,
    required this.syncNote,
    required this.teamsCount,
    required this.generalsCount,
    required this.tacticsCount,
    required this.preservedLocalCount,
  });
}

/// Đồng bộ dữ liệu game 1 chiều từ PC (tqmth_sync.json trên GitHub / Secret Gist)
/// về điện thoại. Không bao giờ đụng vào `settings` hay Gemini API Key.
class PcSyncService {
  static const _urlKey = 'pc_sync_url';
  static const _lastSyncKey = 'pc_last_sync_at';

  final BackupService _backup;
  final SettingsRepository _settings;
  final http.Client _client;

  PcSyncService({
    required BackupService backup,
    required SettingsRepository settings,
    http.Client? client,
  })  : _backup = backup,
        _settings = settings,
        _client = client ?? http.Client();

  Future<String> getSyncUrl() async {
    final saved = await _settings.get(_urlKey);
    if (saved == null || saved.trim().isEmpty) return kDefaultSyncUrl;
    return saved.trim();
  }

  Future<void> setSyncUrl(String url) async {
    final trimmed = url.trim();
    await _settings.set(_urlKey, trimmed.isEmpty ? kDefaultSyncUrl : trimmed);
  }

  Future<String?> getLastSyncedAt() => _settings.get(_lastSyncKey);

  Future<PcSyncResult> syncFromPc({bool preserveLocalCustom = true}) async {
    final baseUrl = await getSyncUrl();
    final sep = baseUrl.contains('?') ? '&' : '?';
    final uri = Uri.parse(
      '$baseUrl${sep}t=${DateTime.now().millisecondsSinceEpoch}',
    );

    final http.Response resp;
    try {
      resp = await _client.get(uri).timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const FormatException(
          'Hết thời gian kết nối tới máy chủ đồng bộ. Vui lòng thử lại.');
    }

    if (resp.statusCode == 404) {
      throw const FormatException(
        'Chưa thấy tệp dữ liệu đồng bộ trên GitHub (404). Hãy chạy sync_to_phone.ps1 trên PC trước.',
      );
    }
    if (resp.statusCode != 200) {
      throw FormatException(
        'Không thể tải dữ liệu đồng bộ (HTTP ${resp.statusCode}).',
      );
    }

    final body = utf8.decode(resp.bodyBytes);
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic> || !decoded.containsKey('teams')) {
      throw const FormatException(
        'Tệp đồng bộ trên GitHub không đúng định dạng Trợ Lý TQMĐTH.',
      );
    }

    final preserved = await _backup.importBackupJson(
      body,
      preserveLocalCustom: preserveLocalCustom,
    );

    final updatedAt = (decoded['updatedAt'] ?? '').toString();
    final syncNote = (decoded['syncNote'] ?? '').toString();
    final now = DateTime.now();
    final syncStamp =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    await _settings.set(_lastSyncKey, syncStamp);

    return PcSyncResult(
      updatedAt: updatedAt,
      syncNote: syncNote,
      teamsCount: (decoded['teams'] as List?)?.length ?? 0,
      generalsCount: (decoded['generals'] as List?)?.length ?? 0,
      tacticsCount: (decoded['tactics'] as List?)?.length ?? 0,
      preservedLocalCount: preserved,
    );
  }
}
