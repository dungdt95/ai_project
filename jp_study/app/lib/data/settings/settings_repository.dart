import 'package:flutter/material.dart' show ThemeMode;

import '../progress_db/progress_database.dart';

/// Khoá trong bảng `app_settings`.
abstract final class SettingKeys {
  static const showFurigana = 'show_furigana';
  static const autoPlayAudio = 'auto_play_audio';
  static const themeMode = 'theme_mode';
  static const driveFolderId = 'drive_folder_id';
  static const googleServerClientId = 'google_server_client_id';
}

class AppSettingsData {
  const AppSettingsData({
    this.showFurigana = true,
    this.autoPlayAudio = true,
    this.themeMode = ThemeMode.system,
    this.driveFolderId = '',
    this.googleServerClientId = '',
  });

  final bool showFurigana;

  /// Tự phát âm khi hiện thẻ flashcard.
  final bool autoPlayAudio;
  final ThemeMode themeMode;
  final String driveFolderId;

  /// Web client ID (OAuth) dùng cho google_sign_in v7; rỗng = dùng giá trị `--dart-define`.
  final String googleServerClientId;

  AppSettingsData copyWith({
    bool? showFurigana,
    bool? autoPlayAudio,
    ThemeMode? themeMode,
    String? driveFolderId,
    String? googleServerClientId,
  }) => AppSettingsData(
    showFurigana: showFurigana ?? this.showFurigana,
    autoPlayAudio: autoPlayAudio ?? this.autoPlayAudio,
    themeMode: themeMode ?? this.themeMode,
    driveFolderId: driveFolderId ?? this.driveFolderId,
    googleServerClientId: googleServerClientId ?? this.googleServerClientId,
  );
}

/// Lưu cài đặt người dùng trong `progress.db` (bảng `app_settings`).
class SettingsRepository {
  SettingsRepository(this._db);

  final ProgressDatabase _db;

  Future<AppSettingsData> load() async {
    final m = await _db.allSettings();
    return AppSettingsData(
      showFurigana: m[SettingKeys.showFurigana] != '0',
      autoPlayAudio: m[SettingKeys.autoPlayAudio] != '0',
      themeMode: _parseTheme(m[SettingKeys.themeMode]),
      driveFolderId: m[SettingKeys.driveFolderId] ?? '',
      googleServerClientId: m[SettingKeys.googleServerClientId] ?? '',
    );
  }

  Future<void> setShowFurigana(bool v) => _db.setSetting(SettingKeys.showFurigana, v ? '1' : '0');

  Future<void> setAutoPlayAudio(bool v) => _db.setSetting(SettingKeys.autoPlayAudio, v ? '1' : '0');

  Future<void> setThemeMode(ThemeMode m) => _db.setSetting(SettingKeys.themeMode, m.name);

  Future<void> setDriveFolderId(String id) => _db.setSetting(SettingKeys.driveFolderId, id);

  Future<void> setGoogleServerClientId(String id) => _db.setSetting(SettingKeys.googleServerClientId, id);

  static ThemeMode _parseTheme(String? s) =>
      ThemeMode.values.firstWhere((m) => m.name == s, orElse: () => ThemeMode.system);
}
